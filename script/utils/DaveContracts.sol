// (c) Cartesi and individual authors (see AUTHORS)
// SPDX-License-Identifier: Apache-2.0

pragma solidity ^0.8.30;

import {VmSafe} from "forge-std-1.17.0/src/Vm.sol";

import {ITournamentFactory} from "prt-contracts/ITournamentFactory.sol";

import {DaveAppFactory} from "../../src/consensus/dave/DaveAppFactory.sol";

import "./ContractDeployers.sol" as G;
import "./CoreContracts.sol" as CoreContracts;
import {storeDeployment} from "./DeploymentStorage.sol";

struct Suite {
    DaveAppFactory daveAppFactory;
}

function deploy(CoreContracts.Suite memory core, ITournamentFactory tournamentFactory)
    returns (Suite memory)
{
    DaveAppFactory daveAppFactory = G.deployDaveAppFactory(
        core.inputBox, core.applicationFactory, tournamentFactory
    );

    return Suite({daveAppFactory: daveAppFactory});
}

function store(VmSafe vmSafe, Suite memory s) {
    storeDeployment(vmSafe, type(DaveAppFactory).name, address(s.daveAppFactory));
}
