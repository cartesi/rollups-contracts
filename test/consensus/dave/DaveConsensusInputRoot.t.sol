// (c) Cartesi and individual authors (see AUTHORS)
// SPDX-License-Identifier: Apache-2.0

pragma solidity ^0.8.30;

import {Test} from "forge-std-1.17.0/src/Test.sol";
import {Vm} from "forge-std-1.17.0/src/Vm.sol";

import {ReferenceProvider} from "cartesi-prt-contracts-3.0.0-beta.2/test/fixtures/ReferenceProvider.sol";
import {ITournament} from "prt-contracts/ITournament.sol";
import {ITournamentFactory} from "prt-contracts/ITournamentFactory.sol";
import {Machine} from "prt-contracts/types/Machine.sol";

import {CanonicalMachine} from "../../../src/common/CanonicalMachine.sol";
import {Inputs} from "../../../src/common/Inputs.sol";
import {DaveConsensus} from "../../../src/consensus/dave/DaveConsensus.sol";
import {IApplication} from "../../../src/dapp/IApplication.sol";
import {IInputBox} from "../../../src/inputs/IInputBox.sol";
import {InputBox} from "../../../src/inputs/InputBox.sol";

/// @notice Holds the Merkle root DaveConsensus gives for an input
/// to the root PRT's reference provider gives for it.
/// @dev In a leaf proof, PRT's state transition has the input written to the
/// memory of the machine, and takes the Merkle root of that memory from the
/// data provider, which is DaveConsensus here. With any other root, the step
/// ends in a state the machine does not reach, and the honest side of a
/// match loses it. PRT holds the root of its reference provider to the
/// Cartesi Machine emulator, in its leaf proof gas suite. This test holds
/// DaveConsensus to that reference.
contract DaveConsensusInputRootTest is Test {
    address constant APP_CONTRACT = address(0x200);
    ITournamentFactory constant TOURNAMENT_FACTORY = ITournamentFactory(address(0x300));
    ITournament constant TOURNAMENT = ITournament(address(0x400));

    function testInputRootsAreThoseOfTheReferenceProvider() external {
        IInputBox inputBox = new InputBox();
        ReferenceProvider referenceProvider = new ReferenceProvider();

        // The InputBox asks the application whether it is foreclosed.
        vm.mockCall(
            APP_CONTRACT, abi.encodeCall(IApplication.isForeclosed, ()), abi.encode(false)
        );

        // An input is the ABI encoding of an `EvmAdvance` call, in which
        // the payload takes whole 32-byte words after a fixed-size head.
        // The payloads below make the smallest input, one that leaves part of
        // its tree empty, and the largest input the InputBox accepts.
        bytes memory emptyInput = abi.encodeCall(
            Inputs.EvmAdvance, (0, address(0), address(0), 0, 0, 0, 0, new bytes(0))
        );
        uint256[3] memory payloadLengths =
            [0, 1000, (CanonicalMachine.INPUT_MAX_SIZE - emptyInput.length) / 32 * 32];

        vm.recordLogs();
        for (uint256 i; i < payloadLengths.length; ++i) {
            bytes memory payload = new bytes(payloadLengths[i]);
            for (uint256 j; j < payload.length; ++j) {
                payload[j] = keccak256(abi.encode(i, j))[0];
            }
            inputBox.addInput(APP_CONTRACT, payload);
        }
        Vm.Log[] memory logs = vm.getRecordedLogs();

        // The provider call does not reach the tournament, so the first
        // epoch, which holds the three inputs, can be sealed against a mock.
        vm.mockCall(
            address(TOURNAMENT_FACTORY),
            abi.encodeWithSelector(ITournamentFactory.instantiate.selector),
            abi.encode(TOURNAMENT)
        );
        DaveConsensus consensus = new DaveConsensus(
            inputBox,
            APP_CONTRACT,
            TOURNAMENT_FACTORY,
            Machine.Hash.wrap(bytes32(0)),
            0,
            address(0),
            new address[](0)
        );

        assertEq(logs.length, payloadLengths.length);
        for (uint256 i; i < logs.length; ++i) {
            bytes memory input = abi.decode(logs[i].data, (bytes));
            referenceProvider.add(input);
            assertEq(
                consensus.provideMerkleRootOfInput(i, input),
                referenceProvider.provideMerkleRootOfInput(i, input)
            );
        }
    }
}
