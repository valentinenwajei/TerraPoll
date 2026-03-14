# TerraPoll

TerraPoll is an on-chain governance protocol built on the Stacks blockchain. It enables communities to drive collective decision-making around green-practice standards and environmental responsibility commitments. Members register, create and vote on environmental governance polls, publish personal or organizational green commitments, and endorse one another's pledges — all recorded transparently on-chain.

---

## Table of Contents

- [Features](#features)
- [Architecture Overview](#architecture-overview)
- [Contract Reference](#contract-reference)
  - [Constants and Error Codes](#constants-and-error-codes)
  - [Data Structures](#data-structures)
  - [Public Functions](#public-functions)
  - [Read-Only Functions](#read-only-functions)
  - [Admin Functions](#admin-functions)
- [Installation](#installation)
- [Running Tests](#running-tests)
- [Deployment](#deployment)
- [Usage Examples](#usage-examples)
- [Security Considerations](#security-considerations)
- [License](#license)

---

## Features

- **Member Registry** — Permissionless self-registration with on-chain reputation tracking.
- **Governance Polls** — Create multi-option environmental polls (2–8 options) with configurable duration and quorum requirements.
- **Tamper-Proof Voting** — One vote per registered member per poll, recorded at the block level.
- **Automatic Finalization** — Any principal can trigger finalization after the poll closes; quorum is enforced before a winner is declared.
- **Green Commitments** — Publish time-bound personal or organizational environmental pledges, optionally linked to a finalized poll.
- **Commitment Endorsements** — Community members can endorse each other's commitments (no self-endorsement).
- **Reputation System** — Reputation scores increase on commitment fulfillment and can be adjusted by the contract owner after off-chain verification.
- **Full Result Readout** — A single read-only call returns the complete per-option vote tally for any poll.

---

## Architecture Overview

```
TerraPoll Contract
│
├── Member Registry        (members map)
├── Poll Lifecycle
│   ├── polls map
│   ├── poll-options map
│   └── votes map
└── Commitment Tracking
    ├── commitments map
    └── commitment-endorsements map
```

All state is stored in on-chain Clarity maps. There are no off-chain dependencies. Block height is used as the time source for poll windows and commitment deadlines.

---

## Contract Reference

### Constants and Error Codes

| Constant | Value | Description |
|---|---|---|
| `MIN-DURATION` | `u144` | Minimum poll duration (~1 day at ~10 min/block) |
| `MAX-DURATION` | `u52560` | Maximum poll duration (~1 year) |
| `MAX-OPTIONS` | `u8` | Maximum number of options per poll |
| `MAX-QUORUM` | `u100` | Maximum quorum percentage |

| Error Constant | Code | Meaning |
|---|---|---|
| `ERR-NOT-AUTHORIZED` | `u100` | Caller is not the contract owner or resource owner |
| `ERR-POLL-NOT-FOUND` | `u101` | Poll ID does not exist |
| `ERR-POLL-ALREADY-EXISTS` | `u102` | Reserved for duplicate detection |
| `ERR-POLL-CLOSED` | `u103` | Poll is no longer accepting votes or is already finalized |
| `ERR-POLL-STILL-OPEN` | `u104` | Poll end block has not been reached yet |
| `ERR-ALREADY-VOTED` | `u105` | Caller already cast a vote on this poll |
| `ERR-INVALID-OPTION` | `u106` | Option index is out of range |
| `ERR-INVALID-DURATION` | `u107` | Duration is outside allowed bounds |
| `ERR-INVALID-TITLE` | `u108` | Title string is empty |
| `ERR-INVALID-QUORUM` | `u109` | Quorum percentage exceeds 100 |
| `ERR-QUORUM-NOT-MET` | `u110` | Insufficient votes to satisfy quorum requirement |
| `ERR-NOT-MEMBER` | `u111` | Caller is not a registered member |
| `ERR-ALREADY-MEMBER` | `u112` | Caller is already registered |
| `ERR-COMMITMENT-NOT-FOUND` | `u113` | Commitment ID does not exist |
| `ERR-COMMITMENT-EXISTS` | `u114` | Reserved for duplicate detection |
| `ERR-INVALID-COMMITMENT` | `u115` | Commitment title is empty or duration is zero |
| `ERR-SELF-ENDORSE` | `u116` | Caller attempted to endorse their own commitment |
| `ERR-ALREADY-ENDORSED` | `u117` | Caller already endorsed this commitment |

---

### Data Structures

#### members

Stores profile and activity data for every registered community member.

| Field | Type | Description |
|---|---|---|
| `joined-at` | `uint` | Block height at registration |
| `polls-created` | `uint` | Number of polls created |
| `votes-cast` | `uint` | Number of votes cast |
| `commitments-made` | `uint` | Number of commitments published |
| `reputation` | `uint` | Reputation score, starts at 100 |

#### polls

Stores metadata for each governance poll.

| Field | Type | Description |
|---|---|---|
| `creator` | `principal` | Address that created the poll |
| `title` | `string-ascii 80` | Poll title |
| `description` | `string-ascii 256` | Poll description |
| `category` | `string-ascii 40` | Environmental category (e.g. "energy", "waste") |
| `start-block` | `uint` | Block height when voting opens |
| `end-block` | `uint` | Block height when voting closes |
| `quorum-pct` | `uint` | Minimum participation percentage required (0 = none) |
| `option-count` | `uint` | Number of active options (2–8) |
| `total-votes` | `uint` | Cumulative votes cast |
| `finalized` | `bool` | Whether the poll has been finalized |
| `winning-option` | `(optional uint)` | Index of the winning option after finalization |

#### poll-options

Stores the label and tally for each option slot.

| Field | Type | Description |
|---|---|---|
| `label` | `string-ascii 80` | Display label for the option |
| `vote-count` | `uint` | Number of votes received |

#### votes

Records each cast vote, keyed by poll ID and voter address.

| Field | Type | Description |
|---|---|---|
| `option-index` | `uint` | Index of the chosen option |
| `cast-at` | `uint` | Block height at which the vote was cast |

#### commitments

Stores each published environmental commitment.

| Field | Type | Description |
|---|---|---|
| `author` | `principal` | Address that published the commitment |
| `title` | `string-ascii 80` | Commitment title |
| `description` | `string-ascii 256` | Commitment description |
| `category` | `string-ascii 40` | Environmental category |
| `target-block` | `uint` | Deadline block height |
| `fulfilled` | `bool` | Whether the author marked it fulfilled |
| `endorsements` | `uint` | Number of endorsements received |
| `linked-poll` | `(optional uint)` | Poll ID that prompted this commitment, if any |

#### commitment-endorsements

Tracks which principals have endorsed a given commitment.

| Field | Type | Description |
|---|---|---|
| `endorsed-at` | `uint` | Block height at which endorsement was recorded |

---

### Public Functions

#### register-member

```clarity
(define-public (register-member))
```

Registers `tx-sender` as a TerraPoll community member. Each principal can register only once. Initializes the member profile with a reputation score of 100 and zero activity counts.

**Returns:** `(ok principal)` on success.

**Errors:** `ERR-ALREADY-MEMBER`

---

#### create-poll

```clarity
(define-public (create-poll
  (title        (string-ascii 80))
  (description  (string-ascii 256))
  (category     (string-ascii 40))
  (duration     uint)
  (quorum-pct   uint)
  (option-count uint)
  (opt0 (string-ascii 80))
  (opt1 (string-ascii 80))
  (opt2 (string-ascii 80))
  (opt3 (string-ascii 80))
  (opt4 (string-ascii 80))
  (opt5 (string-ascii 80))
  (opt6 (string-ascii 80))
  (opt7 (string-ascii 80))
))
```

Creates a new environmental governance poll. The caller must be a registered member. Provide labels for the first `option-count` slots; pass an empty string `""` for unused slots (indices beyond `option-count - 1`).

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 80` | Non-empty poll title |
| `description` | `string-ascii 256` | Detailed description of the question |
| `category` | `string-ascii 40` | Environmental category (e.g. "energy", "waste", "water", "biodiversity") |
| `duration` | `uint` | Poll length in blocks (144–52560) |
| `quorum-pct` | `uint` | Minimum percentage of members that must vote (0–100; 0 disables quorum) |
| `option-count` | `uint` | Number of meaningful options (2–8) |
| `opt0`–`opt7` | `string-ascii 80` | Option labels; pass `""` for unused slots |

**Returns:** `(ok uint)` — the new poll ID.

**Errors:** `ERR-NOT-MEMBER`, `ERR-INVALID-TITLE`, `ERR-INVALID-DURATION`, `ERR-INVALID-QUORUM`, `ERR-INVALID-OPTION`

---

#### cast-vote

```clarity
(define-public (cast-vote (poll-id uint) (option-index uint)))
```

Casts a vote on an open poll. Each registered member may vote exactly once per poll.

| Parameter | Type | Description |
|---|---|---|
| `poll-id` | `uint` | ID of the target poll |
| `option-index` | `uint` | Zero-based index of the chosen option |

**Returns:** `(ok uint)` — the poll ID.

**Errors:** `ERR-NOT-MEMBER`, `ERR-POLL-NOT-FOUND`, `ERR-POLL-CLOSED`, `ERR-ALREADY-VOTED`, `ERR-INVALID-OPTION`

---

#### finalize-poll

```clarity
(define-public (finalize-poll (poll-id uint)))
```

Finalizes a poll after its end block has passed. Can be called by any principal. Checks quorum if one was required, determines the winning option by highest vote count, and marks the poll as finalized.

| Parameter | Type | Description |
|---|---|---|
| `poll-id` | `uint` | ID of the poll to finalize |

**Returns:** `(ok uint)` — the poll ID.

**Errors:** `ERR-POLL-NOT-FOUND`, `ERR-POLL-STILL-OPEN`, `ERR-POLL-CLOSED` (already finalized), `ERR-QUORUM-NOT-MET`

---

#### make-commitment

```clarity
(define-public (make-commitment
  (title        (string-ascii 80))
  (description  (string-ascii 256))
  (category     (string-ascii 40))
  (duration     uint)
  (linked-poll  (optional uint))
))
```

Publishes a new personal or organizational environmental commitment. The caller must be a registered member.

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 80` | Non-empty commitment title |
| `description` | `string-ascii 256` | Description of the pledge |
| `category` | `string-ascii 40` | Environmental category |
| `duration` | `uint` | Blocks until the commitment deadline (must be greater than zero) |
| `linked-poll` | `(optional uint)` | Optional poll ID that motivated this commitment |

**Returns:** `(ok uint)` — the new commitment ID.

**Errors:** `ERR-NOT-MEMBER`, `ERR-INVALID-COMMITMENT`

---

#### fulfill-commitment

```clarity
(define-public (fulfill-commitment (commitment-id uint)))
```

Marks the caller's own commitment as fulfilled. Increases the caller's reputation score by 10 points.

| Parameter | Type | Description |
|---|---|---|
| `commitment-id` | `uint` | ID of the commitment to fulfill |

**Returns:** `(ok uint)` — the commitment ID.

**Errors:** `ERR-COMMITMENT-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-ALREADY-VOTED` (already fulfilled)

---

#### endorse-commitment

```clarity
(define-public (endorse-commitment (commitment-id uint)))
```

Adds the caller's endorsement to another member's commitment. Each principal can endorse a given commitment only once and cannot endorse their own.

| Parameter | Type | Description |
|---|---|---|
| `commitment-id` | `uint` | ID of the commitment to endorse |

**Returns:** `(ok uint)` — the commitment ID.

**Errors:** `ERR-COMMITMENT-NOT-FOUND`, `ERR-NOT-MEMBER`, `ERR-SELF-ENDORSE`, `ERR-ALREADY-ENDORSED`

---

### Read-Only Functions

| Function | Parameters | Returns | Description |
|---|---|---|---|
| `get-poll` | `poll-id uint` | `(optional poll)` | Returns full poll metadata for a given ID |
| `get-poll-option` | `poll-id uint`, `option-index uint` | `(optional option)` | Returns label and vote count for a single option |
| `get-vote` | `poll-id uint`, `voter principal` | `(optional vote)` | Returns a member's recorded vote on a poll |
| `get-member` | `who principal` | `(optional member)` | Returns member profile for a given principal |
| `get-commitment` | `commitment-id uint` | `(optional commitment)` | Returns full commitment record |
| `get-endorsement` | `commitment-id uint`, `endorser principal` | `(optional endorsement)` | Returns endorsement record if it exists |
| `get-total-members` | none | `uint` | Returns total number of registered members |
| `get-poll-count` | none | `uint` | Returns total number of polls created |
| `get-commitment-count` | none | `uint` | Returns total number of commitments published |
| `is-registered` | `who principal` | `bool` | Returns true if the principal is a registered member |
| `poll-is-open` | `poll-id uint` | `bool` | Returns true if the poll is currently accepting votes |
| `get-poll-results` | `poll-id uint` | `(optional results)` | Returns total votes, finalization status, winning option, and per-option vote counts for all 8 slots |

---

### Admin Functions

#### adjust-reputation

```clarity
(define-public (adjust-reputation (member principal) (delta-up uint) (delta-down uint)))
```

Allows the contract owner to manually adjust a member's reputation score, for example after off-chain verification of a fulfilled commitment. Applies `delta-up` (increase) and `delta-down` (decrease) simultaneously; the result is floored at zero.

| Parameter | Type | Description |
|---|---|---|
| `member` | `principal` | The member whose reputation is being adjusted |
| `delta-up` | `uint` | Amount to add to the current reputation |
| `delta-down` | `uint` | Amount to subtract from the current reputation |

**Returns:** `(ok uint)` — the new reputation score.

**Errors:** `ERR-NOT-MEMBER`, `ERR-NOT-AUTHORIZED`

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0.0 or later
- [Node.js](https://nodejs.org/) v18 or later (for frontend tooling, optional)
- [Git](https://git-scm.com/)

### Install Clarinet

On macOS via Homebrew:

```bash
brew install clarinet
```

On Linux or Windows (via cargo):

```bash
cargo install clarinet
```

Verify the installation:

```bash
clarinet --version
```

### Clone and Initialize the Project

```bash
git clone https://github.com/your-org/terrapoll.git
cd terrapoll
clarinet check
```

`clarinet check` parses all Clarity contracts and reports any syntax or type errors.

---

## Running Tests

Unit tests are located in the `tests/` directory and use the Clarinet testing framework with Vitest.

Install test dependencies:

```bash
npm install
```

Run all tests:

```bash
clarinet test
```

Run a specific test file:

```bash
clarinet test tests/terrapoll_test.ts
```

Launch the interactive Clarinet console for manual exploration:

```bash
clarinet console
```

Within the console you can call any contract function directly:

```
>> (contract-call? .terrapoll register-member)
```

---

## Deployment

### Deploy to Devnet (Local)

Start a local Stacks devnet:

```bash
clarinet devnet start
```

In a separate terminal, deploy the contract to the running devnet:

```bash
clarinet deployments apply --devnet
```

### Deploy to Testnet

1. Ensure your `Clarinet.toml` and `deployments/testnet.yaml` are configured with the correct deployer address.

2. Fund the deployer address with testnet STX from the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

3. Apply the deployment plan:

```bash
clarinet deployments apply --testnet
```

4. Confirm the transaction on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Deploy to Mainnet

1. Review and audit the contract thoroughly before mainnet deployment.

2. Update `deployments/mainnet.yaml` with the correct deployer address and verify the fee settings.

3. Apply the mainnet deployment:

```bash
clarinet deployments apply --mainnet
```

4. Confirm the transaction on the [Stacks Explorer](https://explorer.hiro.so/).

---

## Usage Examples

The following examples use the Clarinet console (`clarinet console`) against a local devnet.

### Register as a Member

```clarity
(contract-call? .terrapoll register-member)
```

### Create a Poll

```clarity
(contract-call? .terrapoll create-poll
  "Renewable Energy Mandate"
  "Should the community adopt a 100% renewable energy standard by 2030?"
  "energy"
  u1440
  u51
  u3
  "Strongly Support"
  "Support with Conditions"
  "Oppose"
  "" "" "" "" ""
)
```

### Cast a Vote

```clarity
(contract-call? .terrapoll cast-vote u1 u0)
```

### Finalize a Poll

```clarity
(contract-call? .terrapoll finalize-poll u1)
```

### View Poll Results

```clarity
(contract-call? .terrapoll get-poll-results u1)
```

### Publish a Commitment

```clarity
(contract-call? .terrapoll make-commitment
  "Zero-Waste Office by Q4"
  "Commit to eliminating single-use plastics and achieving zero-waste status in our office."
  "waste"
  u8640
  (some u1)
)
```

### Endorse a Commitment

```clarity
(contract-call? .terrapoll endorse-commitment u1)
```

### Fulfill a Commitment

```clarity
(contract-call? .terrapoll fulfill-commitment u1)
```

---

## Security Considerations

- **Membership gating** — All write actions (poll creation, voting, commitments, endorsements) require prior registration, limiting spam from arbitrary principals.
- **One-vote enforcement** — The `votes` map uses `(poll-id, voter)` as a composite key; duplicate votes are rejected before any state mutation.
- **Quorum at finalization** — Quorum is evaluated at finalization time against the live `total-members` counter; a poll with a quorum requirement cannot be finalized if participation was insufficient.
- **No self-endorsement** — The `endorse-commitment` function explicitly rejects callers who attempt to endorse their own commitment.
- **Reputation floor** — The `adjust-reputation` admin function floors the result at zero to prevent integer underflow.
- **Contract owner privilege** — Only the `CONTRACT-OWNER` (set to `tx-sender` at deployment) can call `adjust-reputation`. Review and restrict this address before mainnet deployment.
- **Block height as time** — Poll windows and commitment deadlines are expressed in block heights. Miners have limited influence over block production timing; factor this into duration choices for high-stakes polls.

---

## License

This project is released under the MIT License. See [LICENSE](LICENSE) for details.