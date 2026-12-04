// (c) Cartesi and individual authors (see AUTHORS)
// SPDX-License-Identifier: Apache-2.0

pragma solidity ^0.8.30;

contract ApplicationForeclosureMock {
    bool public isForeclosed;

    function foreclose() external {
        isForeclosed = true;
    }
}
