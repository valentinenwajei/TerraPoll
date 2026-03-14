;; TerraPoll - Collective Decision-Making for Green-Practice Standards
;; Drives environmental responsibility commitments through on-chain governance polls

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-AUTHORIZED         (err u100))
(define-constant ERR-POLL-NOT-FOUND         (err u101))
(define-constant ERR-POLL-ALREADY-EXISTS    (err u102))
(define-constant ERR-POLL-CLOSED            (err u103))
(define-constant ERR-POLL-STILL-OPEN        (err u104))
(define-constant ERR-ALREADY-VOTED          (err u105))
(define-constant ERR-INVALID-OPTION         (err u106))
(define-constant ERR-INVALID-DURATION       (err u107))
(define-constant ERR-INVALID-TITLE          (err u108))
(define-constant ERR-INVALID-QUORUM         (err u109))
(define-constant ERR-QUORUM-NOT-MET         (err u110))
(define-constant ERR-NOT-MEMBER             (err u111))
(define-constant ERR-ALREADY-MEMBER         (err u112))
(define-constant ERR-COMMITMENT-NOT-FOUND   (err u113))
(define-constant ERR-COMMITMENT-EXISTS      (err u114))
(define-constant ERR-INVALID-COMMITMENT     (err u115))
(define-constant ERR-SELF-ENDORSE           (err u116))
(define-constant ERR-ALREADY-ENDORSED       (err u117))

(define-constant MIN-DURATION    u144)     ;; ~1 day in blocks
(define-constant MAX-DURATION    u52560)   ;; ~1 year in blocks
(define-constant MAX-OPTIONS     u8)
(define-constant MAX-QUORUM      u100)

;; ============================================================
;; Data Maps and Vars
;; ============================================================

;; Global counters
(define-data-var poll-nonce       uint u0)
(define-data-var commitment-nonce uint u0)
(define-data-var total-members    uint u0)

;; Member registry -- only registered members can create polls and vote
(define-map members
  { member: principal }
  {
    joined-at:        uint,   ;; block height
    polls-created:    uint,
    votes-cast:       uint,
    commitments-made: uint,
    reputation:       uint    ;; starts at 100, adjusted by outcomes
  }
)

;; Poll storage
(define-map polls
  { poll-id: uint }
  {
    creator:        principal,
    title:          (string-ascii 80),
    description:    (string-ascii 256),
    category:       (string-ascii 40),  ;; e.g. "energy", "waste", "water", "biodiversity"
    start-block:    uint,
    end-block:      uint,
    quorum-pct:     uint,               ;; percentage of members needed (0 = no quorum)
    option-count:   uint,               ;; how many options exist (2-8)
    total-votes:    uint,
    finalized:      bool,
    winning-option: (optional uint)
  }
)

;; Poll options (up to MAX-OPTIONS per poll)
(define-map poll-options
  { poll-id: uint, option-index: uint }
  {
    label:      (string-ascii 80),
    vote-count: uint
  }
)

;; Vote records -- one vote per member per poll
(define-map votes
  { poll-id: uint, voter: principal }
  {
    option-index: uint,
    cast-at:      uint   ;; block height
  }
)

;; Environmental commitment records
(define-map commitments
  { commitment-id: uint }
  {
    author:       principal,
    title:        (string-ascii 80),
    description:  (string-ascii 256),
    category:     (string-ascii 40),
    target-block: uint,    ;; deadline block height
    fulfilled:    bool,
    endorsements: uint,
    linked-poll:  (optional uint)   ;; optional poll that prompted this commitment
  }
)

;; Track which principals have endorsed a commitment
(define-map commitment-endorsements
  { commitment-id: uint, endorser: principal }
  { endorsed-at: uint }
)

;; ============================================================
;; Private Helpers
;; ============================================================

(define-private (is-member (who principal))
  (is-some (map-get? members { member: who }))
)

(define-private (is-poll-open (poll-id uint))
  (match (map-get? polls { poll-id: poll-id })
    poll (and
           (>= stacks-block-height (get start-block poll))
           (<  stacks-block-height (get end-block poll))
           (not (get finalized poll)))
    false
  )
)

(define-private (increment-poll-nonce)
  (let ((next (+ (var-get poll-nonce) u1)))
    (var-set poll-nonce next)
    next
  )
)

(define-private (increment-commitment-nonce)
  (let ((next (+ (var-get commitment-nonce) u1)))
    (var-set commitment-nonce next)
    next
  )
)

;; Tally votes across options to find the winner (up to 8 options)
(define-private (tally-winner (poll-id uint) (option-count uint))
  (let (
    (v0 (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u0 }))))
    (v1 (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u1 }))))
    (v2 (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u2 }))))
    (v3 (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u3 }))))
    (v4 (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u4 }))))
    (v5 (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u5 }))))
    (v6 (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u6 }))))
    (v7 (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u7 }))))
    ;; sequential max -- pick highest vote-count index
    (i1 (if (> v1 v0) u1 u0))
    (b1 (if (> v1 v0) v1 v0))
    (i2 (if (and (> option-count u2) (> v2 b1)) u2 i1))
    (b2 (if (and (> option-count u2) (> v2 b1)) v2 b1))
    (i3 (if (and (> option-count u3) (> v3 b2)) u3 i2))
    (b3 (if (and (> option-count u3) (> v3 b2)) v3 b2))
    (i4 (if (and (> option-count u4) (> v4 b3)) u4 i3))
    (b4 (if (and (> option-count u4) (> v4 b3)) v4 b3))
    (i5 (if (and (> option-count u5) (> v5 b4)) u5 i4))
    (b5 (if (and (> option-count u5) (> v5 b4)) v5 b4))
    (i6 (if (and (> option-count u6) (> v6 b5)) u6 i5))
    (b6 (if (and (> option-count u6) (> v6 b5)) v6 b5))
    (i7 (if (and (> option-count u7) (> v7 b6)) u7 i6))
  )
    i7
  )
)

;; ============================================================
;; Member Management (Public)
;; ============================================================

;; Register as a TerraPoll community member
(define-public (register-member)
  (begin
    (asserts! (not (is-member tx-sender)) ERR-ALREADY-MEMBER)
    (map-set members
      { member: tx-sender }
      {
        joined-at:        stacks-block-height,
        polls-created:    u0,
        votes-cast:       u0,
        commitments-made: u0,
        reputation:       u100
      }
    )
    (var-set total-members (+ (var-get total-members) u1))
    (ok tx-sender)
  )
)

;; ============================================================
;; Poll Lifecycle (Public)
;; ============================================================

;; Create a new environmental governance poll.
;; Provide exactly option-count meaningful labels; unused slots pass "".
(define-public (create-poll
    (title        (string-ascii 80))
    (description  (string-ascii 256))
    (category     (string-ascii 40))
    (duration     uint)             ;; in blocks
    (quorum-pct   uint)             ;; 0-100
    (option-count uint)             ;; 2-8
    (opt0 (string-ascii 80))
    (opt1 (string-ascii 80))
    (opt2 (string-ascii 80))
    (opt3 (string-ascii 80))
    (opt4 (string-ascii 80))
    (opt5 (string-ascii 80))
    (opt6 (string-ascii 80))
    (opt7 (string-ascii 80))
  )
  (let (
    (caller  tx-sender)
    (poll-id (increment-poll-nonce))
    (start   stacks-block-height)
    (end     (+ stacks-block-height duration))
  )
    ;; Guards
    (asserts! (is-member caller)                       ERR-NOT-MEMBER)
    (asserts! (> (len title) u0)                       ERR-INVALID-TITLE)
    (asserts! (and (>= duration MIN-DURATION)
                   (<= duration MAX-DURATION))         ERR-INVALID-DURATION)
    (asserts! (<= quorum-pct MAX-QUORUM)               ERR-INVALID-QUORUM)
    (asserts! (and (>= option-count u2)
                   (<= option-count MAX-OPTIONS))      ERR-INVALID-OPTION)

    ;; Store poll metadata
    (map-set polls
      { poll-id: poll-id }
      {
        creator:        caller,
        title:          title,
        description:    description,
        category:       category,
        start-block:    start,
        end-block:      end,
        quorum-pct:     quorum-pct,
        option-count:   option-count,
        total-votes:    u0,
        finalized:      false,
        winning-option: none
      }
    )

    ;; Store all eight option slots (unused slots have empty labels)
    (map-set poll-options { poll-id: poll-id, option-index: u0 } { label: opt0, vote-count: u0 })
    (map-set poll-options { poll-id: poll-id, option-index: u1 } { label: opt1, vote-count: u0 })
    (map-set poll-options { poll-id: poll-id, option-index: u2 } { label: opt2, vote-count: u0 })
    (map-set poll-options { poll-id: poll-id, option-index: u3 } { label: opt3, vote-count: u0 })
    (map-set poll-options { poll-id: poll-id, option-index: u4 } { label: opt4, vote-count: u0 })
    (map-set poll-options { poll-id: poll-id, option-index: u5 } { label: opt5, vote-count: u0 })
    (map-set poll-options { poll-id: poll-id, option-index: u6 } { label: opt6, vote-count: u0 })
    (map-set poll-options { poll-id: poll-id, option-index: u7 } { label: opt7, vote-count: u0 })

    ;; Update creator stats
    (match (map-get? members { member: caller })
      m (map-set members { member: caller }
          (merge m { polls-created: (+ (get polls-created m) u1) }))
      false
    )

    (ok poll-id)
  )
)

;; Cast a vote on an open poll (one vote per member)
(define-public (cast-vote (poll-id uint) (option-index uint))
  (let (
    (caller tx-sender)
    (poll   (unwrap! (map-get? polls { poll-id: poll-id }) ERR-POLL-NOT-FOUND))
    (opt    (unwrap! (map-get? poll-options { poll-id: poll-id, option-index: option-index })
                     ERR-INVALID-OPTION))
  )
    (asserts! (is-member caller)                                               ERR-NOT-MEMBER)
    (asserts! (is-poll-open poll-id)                                           ERR-POLL-CLOSED)
    (asserts! (is-none (map-get? votes { poll-id: poll-id, voter: caller }))   ERR-ALREADY-VOTED)
    (asserts! (< option-index (get option-count poll))                         ERR-INVALID-OPTION)

    ;; Record the vote
    (map-set votes
      { poll-id: poll-id, voter: caller }
      { option-index: option-index, cast-at: stacks-block-height }
    )

    ;; Increment option tally
    (map-set poll-options
      { poll-id: poll-id, option-index: option-index }
      (merge opt { vote-count: (+ (get vote-count opt) u1) })
    )

    ;; Increment poll total
    (map-set polls
      { poll-id: poll-id }
      (merge poll { total-votes: (+ (get total-votes poll) u1) })
    )

    ;; Update voter stats
    (match (map-get? members { member: caller })
      m (map-set members { member: caller }
          (merge m { votes-cast: (+ (get votes-cast m) u1) }))
      false
    )

    (ok poll-id)
  )
)

;; Finalize a poll once it has closed (callable by anyone)
(define-public (finalize-poll (poll-id uint))
  (let (
    (poll          (unwrap! (map-get? polls { poll-id: poll-id }) ERR-POLL-NOT-FOUND))
    (members-total (var-get total-members))
  )
    (asserts! (>= stacks-block-height (get end-block poll)) ERR-POLL-STILL-OPEN)
    (asserts! (not (get finalized poll))                    ERR-POLL-CLOSED)

    ;; Check quorum if required
    (let (
      (quorum-needed (get quorum-pct poll))
      (votes-cast    (get total-votes poll))
      (quorum-votes  (if (> members-total u0)
                       (/ (* members-total quorum-needed) u100)
                       u0))
    )
      (asserts! (or (is-eq quorum-needed u0)
                    (>= votes-cast quorum-votes))
                ERR-QUORUM-NOT-MET)

      ;; Determine winner and finalize
      (let ((winner (tally-winner poll-id (get option-count poll))))
        (map-set polls
          { poll-id: poll-id }
          (merge poll {
            finalized:      true,
            winning-option: (some winner)
          })
        )
        (ok poll-id)
      )
    )
  )
)

;; ============================================================
;; Environmental Commitment Tracking (Public)
;; ============================================================

;; Publish a personal or organizational green commitment
(define-public (make-commitment
    (title        (string-ascii 80))
    (description  (string-ascii 256))
    (category     (string-ascii 40))
    (duration     uint)            ;; blocks until deadline
    (linked-poll  (optional uint)) ;; optionally link to a finalized poll
  )
  (let (
    (caller       tx-sender)
    (cid          (increment-commitment-nonce))
    (target-block (+ stacks-block-height duration))
  )
    (asserts! (is-member caller)    ERR-NOT-MEMBER)
    (asserts! (> (len title) u0)    ERR-INVALID-COMMITMENT)
    (asserts! (> duration u0)       ERR-INVALID-COMMITMENT)

    (map-set commitments
      { commitment-id: cid }
      {
        author:       caller,
        title:        title,
        description:  description,
        category:     category,
        target-block: target-block,
        fulfilled:    false,
        endorsements: u0,
        linked-poll:  linked-poll
      }
    )

    ;; Update author stats
    (match (map-get? members { member: caller })
      m (map-set members { member: caller }
          (merge m { commitments-made: (+ (get commitments-made m) u1) }))
      false
    )

    (ok cid)
  )
)

;; Mark your own commitment as fulfilled
(define-public (fulfill-commitment (commitment-id uint))
  (let (
    (caller tx-sender)
    (c      (unwrap! (map-get? commitments { commitment-id: commitment-id })
                     ERR-COMMITMENT-NOT-FOUND))
  )
    (asserts! (is-eq caller (get author c)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get fulfilled c))       ERR-ALREADY-VOTED)

    (map-set commitments
      { commitment-id: commitment-id }
      (merge c { fulfilled: true })
    )

    ;; Boost reputation for fulfillment
    (match (map-get? members { member: caller })
      m (map-set members { member: caller }
          (merge m { reputation: (+ (get reputation m) u10) }))
      false
    )
    (ok commitment-id)
  )
)

;; Endorse another member's commitment (one endorsement per principal)
(define-public (endorse-commitment (commitment-id uint))
  (let (
    (caller tx-sender)
    (c      (unwrap! (map-get? commitments { commitment-id: commitment-id })
                     ERR-COMMITMENT-NOT-FOUND))
  )
    (asserts! (is-member caller)                                             ERR-NOT-MEMBER)
    (asserts! (not (is-eq caller (get author c)))                            ERR-SELF-ENDORSE)
    (asserts! (is-none (map-get? commitment-endorsements
                         { commitment-id: commitment-id, endorser: caller }))
                                                                             ERR-ALREADY-ENDORSED)

    (map-set commitment-endorsements
      { commitment-id: commitment-id, endorser: caller }
      { endorsed-at: stacks-block-height }
    )
    (map-set commitments
      { commitment-id: commitment-id }
      (merge c { endorsements: (+ (get endorsements c) u1) })
    )
    (ok commitment-id)
  )
)

;; ============================================================
;; Admin (Owner-Only)
;; ============================================================

;; Adjust a member's reputation manually (e.g. after off-chain verification)
(define-public (adjust-reputation (member principal) (delta-up uint) (delta-down uint))
  (let (
    (m (unwrap! (map-get? members { member: member }) ERR-NOT-MEMBER))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (let (
      (current (get reputation m))
      (new-rep (if (>= (+ current delta-up) delta-down)
                 (- (+ current delta-up) delta-down)
                 u0))
    )
      (map-set members { member: member }
        (merge m { reputation: new-rep }))
      (ok new-rep)
    )
  )
)

;; ============================================================
;; Read-Only Functions
;; ============================================================

(define-read-only (get-poll (poll-id uint))
  (map-get? polls { poll-id: poll-id })
)

(define-read-only (get-poll-option (poll-id uint) (option-index uint))
  (map-get? poll-options { poll-id: poll-id, option-index: option-index })
)

(define-read-only (get-vote (poll-id uint) (voter principal))
  (map-get? votes { poll-id: poll-id, voter: voter })
)

(define-read-only (get-member (who principal))
  (map-get? members { member: who })
)

(define-read-only (get-commitment (commitment-id uint))
  (map-get? commitments { commitment-id: commitment-id })
)

(define-read-only (get-endorsement (commitment-id uint) (endorser principal))
  (map-get? commitment-endorsements { commitment-id: commitment-id, endorser: endorser })
)

(define-read-only (get-total-members)
  (var-get total-members)
)

(define-read-only (get-poll-count)
  (var-get poll-nonce)
)

(define-read-only (get-commitment-count)
  (var-get commitment-nonce)
)

(define-read-only (is-registered (who principal))
  (is-some (map-get? members { member: who }))
)

(define-read-only (poll-is-open (poll-id uint))
  (is-poll-open poll-id)
)

;; Return a full vote-tally summary for a given poll
(define-read-only (get-poll-results (poll-id uint))
  (match (map-get? polls { poll-id: poll-id })
    poll (some {
      total-votes:    (get total-votes poll),
      finalized:      (get finalized poll),
      winning-option: (get winning-option poll),
      option-count:   (get option-count poll),
      opt0-votes: (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u0 }))),
      opt1-votes: (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u1 }))),
      opt2-votes: (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u2 }))),
      opt3-votes: (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u3 }))),
      opt4-votes: (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u4 }))),
      opt5-votes: (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u5 }))),
      opt6-votes: (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u6 }))),
      opt7-votes: (default-to u0 (get vote-count (map-get? poll-options { poll-id: poll-id, option-index: u7 })))
    })
    none
  )
)
