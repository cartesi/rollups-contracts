# Deployment Guide

This document aims to streamline the process of deploying
the Cartesi Rollups contracts to EVM-compatible blockchains.

## Steps

1. Make sure the correct version of Foundry is installed.

```bash
make check-foundry-version
```

2. Install the project dependencies through Soldeer.

```bash
make install-deps
```

3. Set the `*_RPC_URL` environment variable to the JSON-RPC API entrypoint of the target chain.
   You can use a public JSON-RPC provider (e.g. from [ChainList](https://chainlist.org/))
   or a service like [Alchemy](https://www.alchemy.com/) or [Infura](https://www.infura.io/).
   In the case of Alchemy, you can simply set the `ALCHEMY_API_KEY` environment variable,
   and the Makefile will seamlessly construct and export the RPC URLs of each chain.
   By default, the Makefile exports public RPC URLs, which may be rate-limited.
   Consult the `foundry.toml` file for environment variables names for each supported chain.
   For example, let us assume we want to deploy to Ethereum Mainnet.

```bash
export ETH_MAINNET_RPC_URL='https://ethereum-rpc.publicnode.com'
```

4. Simulate the deployment in the target chain.
   If any warnings arise, please consult the [Troubleshooting](#troubleshooting) section and address them.
   Ignoring such warnings is strongly discouraged.
   Deployment options are passed down through the `DEPLOY_OPTS` variable.

```bash
make deploy-eth-mainnet DEPLOY_OPTS="--non-interactive"
```

5. If simulation succeeds without warnings, check if a deployment cost estimate (like the one below) is displayed.
   If so, you may fund your wallet with the estimated amount.
   If not, this means that all contracts have been deployed to the target chain already!
   In this case, you can already find the deployment addresses under the `deployments/<chain-id>`.

```
==========================

Chain 1

Estimated gas price: 0.082096297 gwei

Estimated total gas used for script: 6223948

Estimated amount required: 0.000510963083520556 ETH

==========================
```

6. Execute the deployment script in broadcast mode by passing the `--broadcast` option.
   You may want to also verify the contracts on Sourcify by passing the `--verify` option.
   Depending on the nature of your wallet, you will need to pass different options.
   You may learn more about wallet configuration by providing the `--help` option.
   For your convenience, here are the most commonly-used wallet options:

   - Private key (plain text): `--private-key <PK>`
   - Keystore (encrypted file): `--keystore <PATH>`, `--account <NAME>`
   - Ledger (hardware wallet): `--ledger`
   - Trezor (hardware wallet): `--trezor`
   - AWS (key management system): `--aws`
   - GCP (key management system): `--gcp`

   With Foundry 1.5.1, the gas limits of Forge's own simulation were about a fifth of what each deployment needs on Ethereum Sepolia.
   A broadcast with them deployed nothing: every transaction was mined and failed, for the core contracts as for `DaveAppFactory`.
   With Foundry 1.10.1 they are enough there, and they still come from the prices that the installed Foundry has for the chain, not from the chain.
   So, when they broadcast, the targets of Ethereum Mainnet and Ethereum Sepolia pass `--skip-simulation` themselves,
   as the deployment scripts of PRT do (see `script/deploy-testnets.sh` and `script/deploy-mainnets.sh` in the PRT dependency).
   With it, Forge takes each gas limit from the chain, and waits for each transaction before it sends the next.
   Do not give the option again in `DEPLOY_OPTS`, for Forge refuses an option given twice.
   The targets of the other networks do not pass it: the list is `SKIP_SIMULATION_CHAINS` in the `Makefile`.

## The Dave contracts

`DaveAppFactory` is deployed to Ethereum Mainnet and Ethereum Sepolia, which are the networks PRT supports, and to the devnets.
On the other networks, the `deploy-*` targets deploy the core contracts only.
The list is `DAVE_CHAINS` in the `Makefile`:
a network joins it once PRT supports it and a validator client runs on it.

`DaveAppFactory` is deployed with the address of the PRT tournament factory.
This project does not deploy the PRT contracts to a live network:
that is done from a PRT release, by the steps of PRT's `docs/runbooks/release.md` (in the [Dave](https://github.com/cartesi/dave) repository).
PRT's `docs/build-system.md` ("Deployment generations") says why a project that depends on PRT does not broadcast it from its own build.

On the networks of the list, the `deploy-*` targets check the version of Foundry and then take three steps.
First they deploy the core contracts, as on the other networks, so that the core contracts wait for nothing.

Then they compute where PRT is.
They run PRT's deployment script from the installed PRT dependency, with the chain ID and nothing else:
no RPC endpoint, and none of the options in `DEPLOY_OPTS`.
Nothing is sent: the script builds the PRT contracts exactly as PRT builds them,
and the address that build gives the tournament factory on the target chain is copied into the `deployments/<chain-id>` of this project.

Last they run `DaveDeploymentScript`, which reads that address and deploys `DaveAppFactory`.
Before it sends anything, the script requires code at that address, and otherwise stops with `TournamentFactoryNotDeployed`:
the target then fails with the core contracts deployed, and is run again once PRT is on the chain (see [Troubleshooting](#tournamentfactorynotdeployed)).
So a broadcast that succeeds has deployed `DaveAppFactory`, or found it deployed.
A simulation does not run the check, and needs nothing on the chain.
It prints an estimate for each of the two scripts that has something left to deploy, and the amount to fund is the last one:
a simulation deploys nothing, so the second script counts the core contracts that are still missing.
Nor does the check run under `--resume`, with which Forge sends the transactions an earlier run saved, and does not run the script.
Each of the two scripts resumes what it saved itself, and one that saved nothing fails with `Deployment not found`.
So, after a run with `--resume`, run the target once more without it: it sends what is still missing, and nothing twice.
After an interrupted broadcast, Forge refuses a plain one until it is given `--resume` or `--start-fresh`.
Once the transactions the interrupted run sent are mined or dropped, prefer `--start-fresh`:
it runs both scripts again, the check included, and one run of the target sends what is still missing.

The address file is written by the same `make deploy-*` run that reads it.
Run by hand, the script reads whatever file is there,
which after a change of the PRT dependency can hold the address of the previous PRT.

The address of the tournament factory published with a release of this project comes from a simulation:
it is computed, and it is the check above that holds it to a chain.

## Troubleshooting

### TournamentFactoryNotDeployed

`DaveDeploymentScript` was asked to broadcast,
and found no code at the address recorded for the PRT tournament factory (see [The Dave contracts](#the-dave-contracts)).
By then the target has deployed the core contracts, whose script it runs first.
Either the PRT contracts were not deployed to the target chain yet,
or the local environment builds them differently from the release that was deployed, and so computes other addresses.
To tell which, compare `deployments/<chain-id>/MultiLevelTournamentFactory.txt`
with the deployment addresses of the PRT release this project depends on
(the `cartesi-prt-contracts` entry of `foundry.toml`, and the asset `cartesi-prt-contracts-<version>-deployment-addresses.tar.gz` of that release),
and ask the chain for the code at the published address, with `cast code`.
If the addresses are the same, PRT has to be deployed, as the `docs/runbooks/release.md` of that release describes (the "Broadcast" step),
and the target run again: it then sends `DaveAppFactory` alone.
If they differ, make sure that dependencies were installed with `make install-deps`,
and that no compiler option is overridden, for instance through a `FOUNDRY_*` environment variable.
The core contracts the target has just deployed were built in that same environment,
so they may not be at the addresses of the release either:
once the environment is right, the target deploys those of the release.

### EIP-3855 is not supported in one or more of the RPCs used

[EIP-3855](https://eips.ethereum.org/EIPS/eip-3855) proposed the introduction of the `PUSH0` (`0x5f`) instruction,
aiming to reduce the size of contract bytecode, and, therefore, deployment costs.
It was included in the Shanghai protocol upgrade, which turned effective in Ethereum Mainnet on April 2023.
Before such upgrade, the `0x5f` opcode did not exist, and therefore its execution would revert.
Deploying contracts with such opcode to networks that did not upgrade to Shanghai is therefore discouraged.
One workaround is to compile the contracts targeting the Paris protocol version by passing the `--evm-version paris` option.
The warning might still appear, but the contract bytecode should not contain the `0x5f` opcode.
