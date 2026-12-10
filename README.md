# Cartesi Rollups Contracts

The Cartesi Rollups Contracts are a set of Solidity smart contracts
that provide Data Availability, Consensus and Settlement to Cartesi Rollups applications.
They are completely permissionless, and can be deployed by anyone to any EVM-compatible chain.
Nevertheless, the Cartesi Foundation, as a form of public good, kindly deploys them
to Ethereum, Arbitrum, Optimism, Base, and their respective testnets.
Deployments to Arbitrum and Arbitrum Sepolia are experimental
(see [Experimental networks](./docs/contracts.md#experimental-networks)).
The factory of the tournament-based settlement module is deployed to Ethereum and Sepolia only,
the networks its dispute resolution contracts support.

Data Availability of user transactions and Consensus over their order is provided by the `InputBox` contract,
while Settlement is provided by the `Application` contract in conjunction with a settlement module.
Currently, we have implemented an authority-based module (`Authority`) and a quorum-based module (`Quorum`).
We have also implemented a tournament-based module (`DaveConsensus`),
which settles each epoch through a tournament of PRT, the dispute resolution contracts of the [Dave] repository.

The Cartesi Rollups Contracts are an integral part of the Cartesi Rollups SDK,
and are used by the [Cartesi Rollups Node], the [Cartesi Rollups Explorer],
and, of course, by Cartesi Rollups applications.
Through simple Solidity interfaces, one can easily send and list user transactions,
deposit assets, submit claims, execute asset withdrawal orders, and more.

## Features

- Supports deposits and withdrawals of several types of assets:
  - [ETH]: the native token of the chain
  - [ERC-20]: regular, fungible tokens
  - [ERC-721]: non-fungible tokens (NFTs)
  - [ERC-1155]: Multi-tokens, both single and batch transfers
- Supports the validation of outputs and output hashes
- Supports the execution of [`CALL`] and [`DELEGATECALL`] vouchers
- Supports Authority, Quorum and tournament-based settlement models
- Includes factory contracts for easy deployment

## Getting started

First, clone this repository.

```sh
git clone https://github.com/cartesi/rollups-contracts.git
```

Then, make sure the correct version of [Foundry] is installed.

```sh
make check-foundry-version
```

Having done that, you can build a local devnet.
The following Makefile target dumps the Anvil state into a `state.json` file
and the deployment addresses into the `deployments/31337` directory.

```sh
make devnet
```

The devnet also carries the PRT contracts, which `DaveAppFactory` depends on,
with the address of their tournament factory in the same directory.
They are deployed by PRT's own script: the tournaments have the two levels of a live network, and the clocks PRT gives a devnet.
`make devnet-three-level` builds, into the same files, a devnet with the three-level table of tournament parameters that PRT keeps for tests,
which has one more level and shorter clocks.

Once built, you can run the local devnet with Anvil.

```sh
anvil --load-state state.json
```

Run this way, Anvil mines a block only when it receives a transaction, and PRT counts time in blocks.
The tournament of an epoch stays open for 8,400 blocks from the block in which the epoch is sealed, and for 450 on the three-level devnet,
and the epoch cannot be settled before its tournament closes.
To see an epoch settled, have Anvil mine a block every second,

```sh
anvil --load-state state.json --block-time 1
```

or mine the blocks at once.

```sh
cast rpc anvil_mine 8400
```

You can then interact with the contracts with Cast.
The following command, for example,
calls the `getDeploymentBlockNumber` function
of the `InputBox` contract
deployed to the local devnet.

```sh
cast call $(cat deployments/31337/InputBox.txt) 'getDeploymentBlockNumber()(uint256)'
```

## Deployment

If you wish to deploy the contracts to a live network, we may suggest our [deployment guide](./docs/deployment.md).

## Verification

If you wish to verify contracts deployed to a live network, we may suggest our [verification guide](./docs/verification.md).

## Documentation

A more in-depth documentation on the contracts can be found [here](./docs/contracts.md).

## Use cases

The Cartesi Rollups Contracts are used by the Cartesi Rollups SDK.
They offer an extensible framework for input relays and output execution.
Here are some examples of use cases:

- Trustless relaying of on-chain information
- Trustless locking of on-chain assets
- Withdrawal of on-chain assets
- Minting of on-chain assets
- Scheduling of on-chain actions
- Liquidity for on-chain assets

## Related projects

The contracts are used by several other projects in the Cartesi ecosystem:

- [Cartesi CLI]
- [Cartesi Rollups Node]
- [Cartesi Rollups Explorer]

## Authors

- Guilherme Dantas ([guidanoli])
- Pedro Argento ([pedroargento])
- Zehui Zheng ([ZzzzHui])

## License

The project is licensed under Apache-2.0.

[Cartesi CLI]: https://github.com/cartesi/cli
[Cartesi Rollups Explorer]: https://github.com/cartesi/rollups-explorer
[Cartesi Rollups Node]: https://github.com/cartesi/rollups-node
[Dave]: https://github.com/cartesi/dave
[ERC-1155]: https://eips.ethereum.org/EIPS/eip-1155
[ERC-20]: https://eips.ethereum.org/EIPS/eip-20
[ERC-721]: https://eips.ethereum.org/EIPS/eip-721
[ETH]: https://ethereum.org/en/eth/
[ZzzzHui]: https://github.com/ZzzzHui
[`CALL`]: https://www.evm.codes/?fork=cancun#f1
[`DELEGATECALL`]: https://www.evm.codes/?fork=cancun#f4
[Foundry]: https://book.getfoundry.sh/getting-started/installation
[guidanoli]: https://github.com/guidanoli
[pedroargento]: https://github.com/pedroargento
