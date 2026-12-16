// (c) Cartesi and individual authors (see AUTHORS)
// SPDX-License-Identifier: Apache-2.0

pragma solidity ^0.8.30;

import {Script} from "forge-std-1.17.0/src/Script.sol";
import {VmSafe} from "forge-std-1.17.0/src/Vm.sol";

// The interface of PRT's state transition is imported for its artifact and
// bindings alone, which this project publishes: no script of this project
// calls the state transition, and nothing else brings the interface into a
// build that skips the tests.
// forge-lint: disable-next-line(unused-import)
import {ICartesiStateTransition} from "prt-contracts/state-transition/ICartesiStateTransition.sol";
import {IMultiLevelTournamentFactory} from "prt-contracts/tournament/factories/IMultiLevelTournamentFactory.sol";

import "./utils/CoreContracts.sol" as CoreContracts;
import "./utils/DaveContracts.sol" as DaveContracts;
import {loadDeployment} from "./utils/DeploymentStorage.sol";

/// @notice Deploys the Dave contracts to a chain where PRT is deployed,
/// after `DeploymentScript` has deployed the core contracts there.
/// @dev The script has a file of its own because Forge saves the transactions
/// of a broadcast by script file, chain and function, and not by contract.
/// In the file of `DeploymentScript`, each of the two scripts would overwrite
/// what the other saved, and `--resume` would resume the wrong one.
contract DaveDeploymentScript is Script {
    /// @notice This error is raised whenever the script is about to broadcast
    /// and there is no contract at the address of the PRT tournament factory.
    /// @param tournamentFactory The address of the PRT tournament factory
    error TournamentFactoryNotDeployed(address tournamentFactory);

    function run() external {
        // The tournament factory belongs to PRT, which is deployed by its own
        // script, from its own package. That script records the address its
        // build of PRT gives on this chain, and the address must have been
        // copied to the deployments of this project before this script runs.
        // The factory is typed by the interface PRT deploys it under, and not
        // by the `ITournamentFactory` that DaveAppFactory asks for: nothing
        // else brings `IMultiLevelTournamentFactory`, whose artifact and
        // bindings this project publishes, into a build that skips the tests.
        IMultiLevelTournamentFactory tournamentFactory = IMultiLevelTournamentFactory(
            loadDeployment(vmSafe, "MultiLevelTournamentFactory")
        );

        // A contract at that address can only have been created from the very
        // bytecode the address was computed from. So, before sending anything,
        // we require one to be there: a PRT that is missing from the chain, or
        // that this build does not reproduce, is then reported at once. A dry
        // run sends nothing, and computes the address of DaveAppFactory
        // regardless.
        if (vmSafe.isContext(VmSafe.ForgeContext.ScriptBroadcast)) {
            require(
                address(tournamentFactory).code.length > 0,
                TournamentFactoryNotDeployed(address(tournamentFactory))
            );
        }

        // The core contracts are taken from the build, and not from the files
        // of an earlier deployment. Where `DeploymentScript` has deployed
        // them, deploying them again sends nothing, and returns them.
        vmSafe.startBroadcast();
        DaveContracts.Suite memory dave =
            DaveContracts.deploy(CoreContracts.deploy(), tournamentFactory);
        vmSafe.stopBroadcast();
        DaveContracts.store(vmSafe, dave);
    }
}
