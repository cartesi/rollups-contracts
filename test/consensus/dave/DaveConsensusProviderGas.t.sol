// (c) Cartesi and individual authors (see AUTHORS)
// SPDX-License-Identifier: Apache-2.0

pragma solidity ^0.8.30;

import {Test} from "forge-std-1.17.0/src/Test.sol";
import {Vm} from "forge-std-1.17.0/src/Vm.sol";

import {LeafProofEnvelope} from "cartesi-prt-contracts-3.0.0-beta.2/test/fixtures/ReferenceProvider.sol";
import {ITournament} from "prt-contracts/ITournament.sol";
import {ITournamentFactory} from "prt-contracts/ITournamentFactory.sol";
import {Machine} from "prt-contracts/types/Machine.sol";

import {CanonicalMachine} from "../../../src/common/CanonicalMachine.sol";
import {Inputs} from "../../../src/common/Inputs.sol";
import {DaveConsensus} from "../../../src/consensus/dave/DaveConsensus.sol";
import {IApplication} from "../../../src/dapp/IApplication.sol";
import {IInputBox} from "../../../src/inputs/IInputBox.sol";
import {InputBox} from "../../../src/inputs/InputBox.sol";

/// @notice Holds DaveConsensus, as the data provider of a PRT leaf proof,
/// to the envelope PRT states for its provider.
/// @dev Whoever wins a leaf match is refunded up to a fixed number of gas
/// units (`Gas.WIN_LEAF_MATCH` in PRT). That number covers PRT's own work
/// plus one call to `provideMerkleRootOfInput` on a provider PRT does not
/// own, and PRT selected it for an input of at most
/// `LeafProofEnvelope.INPUT_BYTES` and a call that costs at most
/// `LeafProofEnvelope.PROVIDER_GAS`. Here, the provider is DaveConsensus
/// and the inputs come from the InputBox, so this test checks both numbers
/// on this side: no input can be larger than the envelope's, and the call
/// on the largest one costs no more than the allowance.
///
/// If it fails, a leaf proof on a large input can cost its sender more than
/// PRT refunds. That is a decision to take with PRT (a cheaper provider,
/// a smaller input limit, or a larger allocation there), not a number to
/// raise here.
contract DaveConsensusProviderGasTest is Test {
    address constant APP_CONTRACT = address(0x200);
    ITournamentFactory constant TOURNAMENT_FACTORY = ITournamentFactory(address(0x300));
    ITournament constant TOURNAMENT = ITournament(address(0x400));

    IInputBox _inputBox;
    DaveConsensus _consensus;
    bytes _largestInput;

    /// @dev Everything the measured call reads is created here and not in
    /// the test: an account or a storage slot already touched in the same
    /// transaction is cheaper to reach, and a leaf proof finds them untouched.
    function setUp() external {
        _inputBox = new InputBox();

        // The InputBox asks the application whether it is foreclosed.
        vm.mockCall(
            APP_CONTRACT, abi.encodeCall(IApplication.isForeclosed, ()), abi.encode(false)
        );

        vm.recordLogs();
        _inputBox.addInput(APP_CONTRACT, new bytes(_largestPayloadLength()));
        Vm.Log[] memory logs = vm.getRecordedLogs();
        _largestInput = abi.decode(logs[0].data, (bytes));

        // The provider call does not reach the tournament,
        // so the first epoch can be sealed against a mock.
        vm.mockCall(
            address(TOURNAMENT_FACTORY),
            abi.encodeWithSelector(ITournamentFactory.instantiate.selector),
            abi.encode(TOURNAMENT)
        );

        _consensus = new DaveConsensus(
            _inputBox,
            APP_CONTRACT,
            TOURNAMENT_FACTORY,
            Machine.Hash.wrap(bytes32(0)),
            0,
            address(0),
            new address[](0)
        );

        // The first epoch holds the input. Past the end of an epoch the
        // provider returns at once, and the test would measure nothing.
        (,, uint256 inputIndexUpperBound,,,,,) = _consensus.getCurrentSealedEpoch();
        assertEq(inputIndexUpperBound, 1);
    }

    function testLargestInputFitsTheEnvelope() external {
        assertLe(CanonicalMachine.INPUT_MAX_SIZE, LeafProofEnvelope.INPUT_BYTES);

        // The input added in `setUp` is the largest the InputBox accepts:
        // a payload one byte longer encodes to one more word, over the limit.
        bytes memory payload = new bytes(_largestPayloadLength() + 1);
        vm.expectPartialRevert(IInputBox.InputTooLarge.selector);
        _inputBox.addInput(APP_CONTRACT, payload);
    }

    /// @dev Runs without call isolation: the two calls below are compared as
    /// calls of one transaction, and with isolation Forge runs each as a
    /// transaction of its own, in which the second finds nothing touched.
    /// forge-config: default.isolate = false
    function testProviderCallOnLargestInputFitsTheAllowance() external view {
        // Read the provider and the input before measuring, so that
        // the reads from this contract's storage are not measured.
        DaveConsensus provider = _consensus;
        bytes memory input = _largestInput;

        uint256 gasUsed = LeafProofEnvelope.providerGas(provider, 0, input);

        assertLe(gasUsed, LeafProofEnvelope.PROVIDER_GAS);

        // A second call finds the consensus and the InputBox already touched,
        // and costs less by at least what reaching two untouched accounts
        // costs more (EIP-2929). Were it not so, the first call would not
        // have measured what a leaf proof pays.
        uint256 gasUsedAgain = LeafProofEnvelope.providerGas(provider, 0, input);
        assertGe(gasUsed, gasUsedAgain + 2 * (2600 - 100));
    }

    /// @notice The longest payload whose input does not exceed the limit.
    /// @dev An input is the ABI encoding of an `EvmAdvance` call, in which
    /// the payload takes whole 32-byte words after a fixed-size head.
    function _largestPayloadLength() internal pure returns (uint256) {
        bytes memory emptyInput = abi.encodeCall(
            Inputs.EvmAdvance, (0, address(0), address(0), 0, 0, 0, 0, new bytes(0))
        );
        return (CanonicalMachine.INPUT_MAX_SIZE - emptyInput.length) / 32 * 32;
    }
}
