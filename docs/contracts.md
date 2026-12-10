# Smart contracts (in-depth)

Cartesi Rollups is supported by several smart contracts,
each with clear responsibilities and well-defined interfaces.
The modules are depicted in the diagram below.
The light blue boxes represent to the core contracts,
while the dark blue boxes represent EOAs and external contracts.

```mermaid
graph TD
    classDef core fill:#00F6FF,color:#000
    classDef external fill:#008DA5,color:#fff
    classDef hasLink text-decoration: underline

    InputBox[Input Box]:::core
    Application:::core
    ApplicationFactory[Application Factory]:::core
    Validator:::external
    EtherPortal[Ether Portal]:::core
    Erc20Portal[ERC-20 Portal]:::core
    Erc721Portal[ERC-721 Portal]:::core
    Erc1155SinglePortal[ERC-1155 Single Transfer Portal]:::core
    Erc1155BatchPortal[ERC-1155 Batch Transfer Portal]:::core
    Consensus:::external

    Erc20[Any ERC-20 token]:::external
    Erc721[Any ERC-721 token]:::external
    Erc1155[Any ERC-1155 token]:::external
    ApplicationOwner[Application Owner]:::external
    Anyone1[Anyone]:::external
    Anyone2[Anyone]:::external
    Anyone3[Anyone]:::external

    Anyone1 -- executeOutput --> Application
    Anyone1 -. validateOutput .-> Application
    Anyone1 -- newApplication --> ApplicationFactory
    ApplicationOwner -- migrateToConsensus ---> Application
    Validator -- submitClaim --> Consensus
    Application -. getEpochHash .-> Consensus
    ApplicationFactory == creates ==> Application
    Anyone2 -- addInput -------> InputBox
    Anyone2 -- depositEther ---> EtherPortal
    EtherPortal -- "Ether transfer" ----> Anyone3
    EtherPortal -- addInput -----> InputBox
    Anyone2 -- depositErc20Tokens ---> Erc20Portal
    Erc20Portal -- transferFrom ----> Erc20
    Erc20Portal -- addInput -----> InputBox
    Anyone2 -- depositErc721Token ---> Erc721Portal
    Erc721Portal -- safeTransferFrom ----> Erc721
    Erc721Portal -- addInput -----> InputBox
    Anyone2 -- depositSingleErc1155Token ---> Erc1155SinglePortal
    Erc1155SinglePortal -- safeTransferFrom ----> Erc1155
    Erc1155SinglePortal -- addInput -----> InputBox
    Anyone2 -- depositBatchErc1155Token ---> Erc1155BatchPortal
    Erc1155BatchPortal -- safeBatchTransferFrom ----> Erc1155
    Erc1155BatchPortal -- addInput -----> InputBox

    class Erc20,Erc721,Erc1155 hasLink
    click Erc20 href "https://eips.ethereum.org/EIPS/eip-20"
    click Erc721 href "https://eips.ethereum.org/EIPS/eip-721"
    click Erc1155 href "https://eips.ethereum.org/EIPS/eip-1155"
```

### Input Box

This module is the one responsible for receiving inputs from users that want to interact with applications.
For each application, the module keeps an append-only list of hashes.
Each hash is derived from the input and some metadata, such as the input sender, and the block timestamp.
All the data needed to reconstruct a hash is available forever on-chain.
As a result, one does not need to trust data providers in order to sync the off-chain machine with the latest input.
Note that this module is completely permissionless, and we leave the off-chain machine to judge whether an input is valid or not.
Each application chooses its input box at deployment (see `IApplication.getInputBox`).
The guarantees above only hold for the canonical input box:
a custom one can forge inputs, which includes portal deposits, and through them, refunds.

### Application

An `Application` contract, just like any other contract on Ethereum, has a unique address.
With this address, an application can own digital assets such as Ether, ERC-20 tokens, and NFTs.
In upcoming sections, we'll explain how applications are able to manage such assets.

### Application Factory

The Application Factory allows anyone to deploy `Application` contracts with a simple function call.
It provides greater security to users, as they know the bytecode could not have been altered.
Applications can also be deployed deterministically, with a salt, at an address that can be calculated beforehand.
With `newApplication`, this address depends only on the constructor arguments and the salt, not on who deploys the application, so anyone can deploy it first.
With `newReservedApplication`, the address also depends on the caller, so only that caller can deploy an application there.
Contracts that deploy applications and then rely on having deployed them should use the reserved variant.
Such contracts should also derive the salt they pass to each factory from every argument of their own that the deployed contract does not receive,
so that each set of arguments deploys a unique instance.
For example, the `SelfHostedApplicationFactory` reserves the addresses of both the application and its authority, through `newReservedApplication` and `newReservedAuthority`, respectively.

### Portals

Portals, as the name suggests, are used to safely teleport assets from the base layer to the execution layer.
It works in the following way.
First, for some types of assets, the user has to allow the portal to deduct the asset(s) from their account.
Second, the user tells the portal to transfer the asset(s) from their account to the application contract.
The portal then adds an input to the application's input box to inform the machine of the transfer that just took place in the base layer.
Finally, the off-chain machine is made aware of the transfer through the input sent by the portal.
Note that the machine must know the address of the portal beforehand in order to validate such input.
Assets transferred to the application contract directly, without a portal, are not reported to the machine.

The application developer can do whatever they want with this information.
For example, they might choose to create a wallet for each user in the execution layer.
There, assets can be managed by users through inputs.
In this sense, one could think of the application contract as a wallet, owned by the off-chain machine.
Anyone can deposit assets there but only the application—through vouchers—can decide on withdrawals.

The withdrawal process is quite simple from the user's perspective.
Typically, the user would first send an input to the application requesting a withdrawal.
This input would then get processed and interpreted by the machine off-chain.
If all goes well, the machine should generate a voucher that, once executed, transfers the asset(s) to the rightful recipient.

Currently, the following types of assets are supported:

- [Ether](https://ethereum.org/en/eth/) (ETH)
- [ERC-20](https://ethereum.org/en/developers/docs/standards/tokens/erc-20/) (Fungible tokens)
- [ERC-721](https://ethereum.org/en/developers/docs/standards/tokens/erc-721/) (Non-fungible tokens)
- [ERC-1155](https://ethereum.org/en/developers/docs/standards/tokens/erc-1155/) (Multi-tokens)

#### Input encoding of deposits

As explained in the previous section, deposits are handled by smart contracts called portals.
Besides transferring assets, these contracts also report such transfers to application back-ends through inputs.

Inputs are encoded with Solidity ABI encoding,
using a mix of [strict](https://docs.soliditylang.org/en/v0.8.25/abi-spec.html#strict-encoding-mode)
and [non-standard packed](https://docs.soliditylang.org/en/v0.8.25/abi-spec.html#non-standard-packed-mode) modes.
In Solidity, strict encoding is performed using `abi.encode`,
while non-standard packed encoding uses `abi.encodePacked`.
Decoding data that was encoded using stict mode is trivial,
and many Ethereum libraries offer this feature out-of-the-box.
Decoding data that was encoded in non-standard packed mode, however,
is not an operation well-supported by libraries in general,
because the encoding can be ambiguous for some schemas.
For this reason, applications might need to perform ad-hoc decoding.

Input encoding performed by portals is specified by the [`InputEncoding`](https://github.com/cartesi/rollups-contracts/blob/main/contracts/common/InputEncoding.sol) Solidity library.

### Vouchers

Vouchers allow applications in the execution layer to interact with contracts in the base layer through message calls.
They are emitted by the off-chain machine, and can be executed by anyone in the base layer.
Each voucher is composed of a destination address, a value, and a payload.
In the case of vouchers destined to Solidity contracts, the payload generally encodes a function call.
Moreover, the value field denotes the amount of Wei to be passed along the message call to the destination.
This field can be used for Ether withdrawals and payable function calls.

A voucher can only be executed once the application's consensus accepts a claim that proves it.
No particular order is imposed on the execution of vouchers.
Although the application contract is indifferent to the contents of the vouchers, it enforces some safety checks.
First, it makes sure the voucher hasn't been successfully executed yet.
Second, it ensures that the voucher has been emitted by the off-chain machine by checking the provided proof if valid.

Because of their generality, vouchers can be used in a wide range of applications.
Below, we show how vouchers can be used to withdraw several types of assets.

| Asset | Destination | Value | Payload |
| :- | :- | :- | :- |
| Ether | Recipient | Transfer amount (in Wei) | `0x` |
| ERC-20 | Token contract | 0 | `transfer(address,uint256)` |
| ERC-721 | Token contract | 0 | `safeTransferFrom(address,address,uint256)` |
| ERC-1155 (1 type) | Token contract | 0 | `safeTransferFrom(address,address,uint256,uint256,data)` |
| ERC-1155 (2+ types) | Token contract | 0 | `safeBatchTransferFrom(address,address,uint256[],uint256[],data)` |

### Notices

Notices are informational statements that can be proved on the base layer.
They're emitted by the off-chain machine and contain a payload, in bytes.
Application developers are free to explore different use cases for notices.
Their generality and negligible cost of emission makes them a powerful tool for integrating with other applications.
Similar to vouchers, notices can only be proved once they have been finalized on-chain and are accompanied by a validity proof.
A chess application could, for example, emit a notice informing the underlying blockchain of the winner of a tournament.
While that information is not necessarily "actionable", it could be used by other applications for different purposes.

### Consensus

This module is responsible for providing valid claims to applications, after reaching some form of consensus.
The interface aims to be very generic, to accommodate many different consensus models.
As of now, the following models have been implemented:

- Authority: managed by a single address, which has complete power over the consensus. Simple, yet quite vulnerable.
- Quorum: managed by a generally small, finite set of validators. Consensus is reached by power of the majority.
- Dave: open to any validator. Each epoch is settled by a tournament that one honest validator is enough to win,
  under the assumptions stated in [its own document](./dave-consensus.md).
  It is an `IOutputsMerkleRootValidator` like the other two, but not an `IConsensus`.

### Dispute Resolution

Some types of consensus may employ a dispute resolution mechanism.
Disputes occur when two or more validators disagree on the state of an application after an epoch.
This situation implies in dishonest behavior for two reasons.
First, the application runs on a deterministic virtual machine, which means that, for every input, there is only one possible output.
Second, the inputs are known and agreed upon beforehand, thanks to the `InputBox` contract.
When such a situation happens, the dispute resolution mechanism employed by the consensus will trigger.
One such type of consensus is Dave, whose tournaments are the PRT contracts of the [Dave](https://github.com/cartesi/dave) repository.

### Experimental networks

Deployments to Arbitrum and Arbitrum Sepolia are experimental.
On Arbitrum chains, `block.number` does not return the chain's own block number,
but an approximation of the Ethereum block number, which the sequencer updates every few seconds
(see [Block numbers and time](https://docs.arbitrum.io/time)).
Since the contracts measure time through `block.number`, this has the following consequences:

- Epoch lengths, claim staging periods, and deployment block numbers are measured in Ethereum blocks.
- The block numbers recorded in inputs and returned by `IApplication.getDeploymentBlockNumber`
  differ from the ones used by the JSON-RPC API (in logs and block headers, for example), which are Arbitrum block numbers.
  Off-chain components must determine the epoch of each input from the block number recorded in it.
- The claim staging period depends on the sequencer's view of Ethereum.
  If this view lags behind and then catches up, a staged claim can be accepted sooner than expected,
  shortening the time the guardian has to react.

The Dave consensus is deployed to fewer networks than the other contracts.
It settles through PRT, which supports Ethereum and its testnet Sepolia only:
it calls the other public chains it registers experimental, and says why
(`docs/dispute-game.md` in the PRT dependency, "Clock model").
So a release deploys `DaveAppFactory` to Ethereum and Sepolia, and lists no address for it on Arbitrum, Optimism and Base, or on their testnets.
Like the other contracts, it can be deployed there by anyone, on a PRT that someone has deployed there.
That would be an experiment: on Arbitrum, for one, no validator client runs at this version.
