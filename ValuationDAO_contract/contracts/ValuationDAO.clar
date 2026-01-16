;; title: ValuationDAO
;; version: 1.0.0
;; summary: Decentralized arbitration for property valuation disputes
;; description: A smart contract enabling property owners to dispute tax valuations
;;              through expert validators and on-chain evidence submission for fair
;;              taxation determination.

;; ==========================================
;; TRAITS
;; ==========================================

;; ==========================================
;; CONSTANTS
;; ==========================================

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-DISPUTE-NOT-FOUND (err u101))
(define-constant ERR-DISPUTE-ALREADY-EXISTS (err u102))
(define-constant ERR-DISPUTE-CLOSED (err u103))
(define-constant ERR-INVALID-STATUS (err u104))
(define-constant ERR-VALIDATOR-NOT-FOUND (err u105))
(define-constant ERR-VALIDATOR-ALREADY-EXISTS (err u106))
(define-constant ERR-NOT-VALIDATOR (err u107))
(define-constant ERR-ALREADY-VOTED (err u108))
(define-constant ERR-EVIDENCE-LIMIT-REACHED (err u109))
(define-constant ERR-INVALID-VALUATION (err u110))
(define-constant ERR-INSUFFICIENT-STAKE (err u111))
(define-constant ERR-VOTING-NOT-STARTED (err u112))
(define-constant ERR-VOTING-ENDED (err u113))
(define-constant ERR-VOTING-NOT-ENDED (err u114))
(define-constant ERR-INVALID-PROPERTY-ID (err u115))
(define-constant ERR-ZERO-AMOUNT (err u116))

;; Dispute status constants
(define-constant STATUS-OPEN u1)
(define-constant STATUS-VOTING u2)
(define-constant STATUS-RESOLVED u3)
(define-constant STATUS-REJECTED u4)

;; Configuration constants
(define-constant MIN-VALIDATOR-STAKE u1000000) ;; 1 STX minimum stake
(define-constant MAX-EVIDENCE-PER-DISPUTE u10)
(define-constant MIN-VALIDATORS-FOR-RESOLUTION u3)
(define-constant VOTING-PERIOD u144) ;; ~1 day in blocks (assuming 10 min blocks)

;; ==========================================
;; DATA VARIABLES
;; ==========================================

;; Counter for dispute IDs
(define-data-var dispute-counter uint u0)

;; Total active validators
(define-data-var total-validators uint u0)

;; Protocol fee percentage (in basis points, 100 = 1%)
(define-data-var protocol-fee-bps uint u250) ;; 2.5%

;; Treasury balance
(define-data-var treasury-balance uint u0)

;; ==========================================
;; DATA MAPS
;; ==========================================

;; Dispute information
(define-map disputes
  { dispute-id: uint }
  {
    property-id: (string-ascii 64),
    owner: principal,
    original-valuation: uint,
    proposed-valuation: uint,
    status: uint,
    evidence-count: uint,
    created-at: uint,
    voting-ends-at: uint,
    final-valuation: uint,
    total-votes: uint,
    uphold-votes: uint,
    reduce-votes: uint
  }
)

;; Evidence submitted for disputes
(define-map evidence
  { dispute-id: uint, evidence-index: uint }
  {
    submitter: principal,
    evidence-hash: (buff 32),
    description: (string-utf8 256),
    submitted-at: uint
  }
)

;; Validator registry
(define-map validators
  { validator: principal }
  {
    stake: uint,
    reputation-score: uint,
    disputes-participated: uint,
    disputes-correct: uint,
    registered-at: uint,
    is-active: bool
  }
)

;; Track validator votes per dispute
(define-map validator-votes
  { dispute-id: uint, validator: principal }
  {
    vote: bool, ;; true = uphold original, false = support reduction
    proposed-value: uint,
    voted-at: uint
  }
)

;; Property dispute history
(define-map property-disputes
  { property-id: (string-ascii 64) }
  { dispute-count: uint, last-dispute-id: uint }
)

;; ==========================================
;; PRIVATE FUNCTIONS
;; ==========================================

;; Check if caller is the contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

;; Check if a principal is a registered and active validator
(define-private (is-active-validator (validator principal))
  (match (map-get? validators { validator: validator })
    validator-data (get is-active validator-data)
    false
  )
)

;; Calculate weighted vote based on reputation
(define-private (calculate-vote-weight (validator principal))
  (match (map-get? validators { validator: validator })
    validator-data
    (let ((reputation (get reputation-score validator-data)))
      (if (>= reputation u100)
        u3
        (if (>= reputation u50)
          u2
          u1
        )
      )
    )
    u0
  )
)

;; Update validator reputation after resolution
(define-private (update-validator-reputation (validator principal) (was-correct bool))
  (match (map-get? validators { validator: validator })
    validator-data
    (let (
      (current-reputation (get reputation-score validator-data))
      (new-reputation (if was-correct
                        (+ current-reputation u10)
                        (if (> current-reputation u5)
                          (- current-reputation u5)
                          u0
                        )
                      ))
      (new-correct (if was-correct
                     (+ (get disputes-correct validator-data) u1)
                     (get disputes-correct validator-data)
                   ))
    )
    (map-set validators
      { validator: validator }
      (merge validator-data {
        reputation-score: new-reputation,
        disputes-correct: new-correct
      })
    ))
    false
  )
)

;; ==========================================
;; PUBLIC FUNCTIONS
;; ==========================================

;; Register as a validator by staking STX
(define-public (register-validator (stake-amount uint))
  (let (
    (caller tx-sender)
  )
    ;; Validate stake amount
    (asserts! (>= stake-amount MIN-VALIDATOR-STAKE) ERR-INSUFFICIENT-STAKE)

    ;; Check not already registered
    (asserts! (is-none (map-get? validators { validator: caller })) ERR-VALIDATOR-ALREADY-EXISTS)

    ;; Transfer stake to contract
    (try! (stx-transfer? stake-amount caller (as-contract tx-sender)))

    ;; Register validator
    (map-set validators
      { validator: caller }
      {
        stake: stake-amount,
        reputation-score: u50, ;; Start with neutral reputation
        disputes-participated: u0,
        disputes-correct: u0,
        registered-at: stacks-block-height,
        is-active: true
      }
    )

    ;; Increment validator count
    (var-set total-validators (+ (var-get total-validators) u1))

    (ok true)
  )
)

;; Deactivate validator and withdraw stake
(define-public (deactivate-validator)
  (let (
    (caller tx-sender)
    (validator-data (unwrap! (map-get? validators { validator: caller }) ERR-VALIDATOR-NOT-FOUND))
  )
    ;; Check validator is active
    (asserts! (get is-active validator-data) ERR-NOT-VALIDATOR)

    ;; Return stake
    (try! (as-contract (stx-transfer? (get stake validator-data) tx-sender caller)))

    ;; Update validator status
    (map-set validators
      { validator: caller }
      (merge validator-data { is-active: false, stake: u0 })
    )

    ;; Decrement validator count
    (var-set total-validators (- (var-get total-validators) u1))

    (ok true)
  )
)

;; Create a new property valuation dispute
(define-public (create-dispute
  (property-id (string-ascii 64))
  (original-valuation uint)
  (proposed-valuation uint)
)
  (let (
    (caller tx-sender)
    (new-dispute-id (+ (var-get dispute-counter) u1))
    (filing-fee (/ (* original-valuation (var-get protocol-fee-bps)) u10000))
  )
    ;; Validate inputs
    (asserts! (> (len property-id) u0) ERR-INVALID-PROPERTY-ID)
    (asserts! (> original-valuation u0) ERR-INVALID-VALUATION)
    (asserts! (> proposed-valuation u0) ERR-INVALID-VALUATION)
    (asserts! (< proposed-valuation original-valuation) ERR-INVALID-VALUATION)

    ;; Collect filing fee
    (if (> filing-fee u0)
      (begin
        (try! (stx-transfer? filing-fee caller (as-contract tx-sender)))
        (var-set treasury-balance (+ (var-get treasury-balance) filing-fee))
      )
      true
    )

    ;; Create the dispute
    (map-set disputes
      { dispute-id: new-dispute-id }
      {
        property-id: property-id,
        owner: caller,
        original-valuation: original-valuation,
        proposed-valuation: proposed-valuation,
        status: STATUS-OPEN,
        evidence-count: u0,
        created-at: stacks-block-height,
        voting-ends-at: u0,
        final-valuation: u0,
        total-votes: u0,
        uphold-votes: u0,
        reduce-votes: u0
      }
    )

    ;; Update property dispute history
    (map-set property-disputes
      { property-id: property-id }
      {
        dispute-count: (+ (default-to u0
          (get dispute-count (map-get? property-disputes { property-id: property-id }))) u1),
        last-dispute-id: new-dispute-id
      }
    )

    ;; Increment counter
    (var-set dispute-counter new-dispute-id)

    (ok new-dispute-id)
  )
)

;; Submit evidence for a dispute
(define-public (submit-evidence
  (dispute-id uint)
  (evidence-hash (buff 32))
  (description (string-utf8 256))
)
  (let (
    (caller tx-sender)
    (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
    (current-evidence-count (get evidence-count dispute))
  )
    ;; Only dispute owner can submit evidence
    (asserts! (is-eq caller (get owner dispute)) ERR-NOT-AUTHORIZED)

    ;; Dispute must be open
    (asserts! (is-eq (get status dispute) STATUS-OPEN) ERR-DISPUTE-CLOSED)

    ;; Check evidence limit
    (asserts! (< current-evidence-count MAX-EVIDENCE-PER-DISPUTE) ERR-EVIDENCE-LIMIT-REACHED)

    ;; Store evidence
    (map-set evidence
      { dispute-id: dispute-id, evidence-index: current-evidence-count }
      {
        submitter: caller,
        evidence-hash: evidence-hash,
        description: description,
        submitted-at: stacks-block-height
      }
    )

    ;; Update dispute evidence count
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute { evidence-count: (+ current-evidence-count u1) })
    )

    (ok current-evidence-count)
  )
)

;; Start voting period for a dispute (owner or contract admin)
(define-public (start-voting (dispute-id uint))
  (let (
    (caller tx-sender)
    (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
  )
    ;; Only owner or contract admin can start voting
    (asserts! (or (is-eq caller (get owner dispute)) (is-contract-owner)) ERR-NOT-AUTHORIZED)

    ;; Dispute must be open
    (asserts! (is-eq (get status dispute) STATUS-OPEN) ERR-INVALID-STATUS)

    ;; Require minimum validators
    (asserts! (>= (var-get total-validators) MIN-VALIDATORS-FOR-RESOLUTION) ERR-INSUFFICIENT-STAKE)

    ;; Update dispute to voting status
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        status: STATUS-VOTING,
        voting-ends-at: (+ stacks-block-height VOTING-PERIOD)
      })
    )

    (ok true)
  )
)

;; Cast vote as a validator
(define-public (cast-vote
  (dispute-id uint)
  (uphold-original bool)
  (suggested-valuation uint)
)
  (let (
    (caller tx-sender)
    (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
    (vote-weight (calculate-vote-weight caller))
  )
    ;; Must be active validator
    (asserts! (is-active-validator caller) ERR-NOT-VALIDATOR)

    ;; Dispute must be in voting status
    (asserts! (is-eq (get status dispute) STATUS-VOTING) ERR-VOTING-NOT-STARTED)

    ;; Voting must not have ended
    (asserts! (<= stacks-block-height (get voting-ends-at dispute)) ERR-VOTING-ENDED)

    ;; Cannot vote twice
    (asserts! (is-none (map-get? validator-votes { dispute-id: dispute-id, validator: caller })) ERR-ALREADY-VOTED)

    ;; Suggested valuation must be valid
    (asserts! (> suggested-valuation u0) ERR-INVALID-VALUATION)

    ;; Record vote
    (map-set validator-votes
      { dispute-id: dispute-id, validator: caller }
      {
        vote: uphold-original,
        proposed-value: suggested-valuation,
        voted-at: stacks-block-height
      }
    )

    ;; Update dispute vote counts
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        total-votes: (+ (get total-votes dispute) vote-weight),
        uphold-votes: (if uphold-original
                        (+ (get uphold-votes dispute) vote-weight)
                        (get uphold-votes dispute)),
        reduce-votes: (if (not uphold-original)
                        (+ (get reduce-votes dispute) vote-weight)
                        (get reduce-votes dispute))
      })
    )

    ;; Update validator participation
    (match (map-get? validators { validator: caller })
      validator-data
      (map-set validators
        { validator: caller }
        (merge validator-data {
          disputes-participated: (+ (get disputes-participated validator-data) u1)
        })
      )
      false
    )

    (ok true)
  )
)

;; Resolve dispute after voting period ends
(define-public (resolve-dispute (dispute-id uint))
  (let (
    (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR-DISPUTE-NOT-FOUND))
    (uphold-votes (get uphold-votes dispute))
    (reduce-votes (get reduce-votes dispute))
  )
    ;; Dispute must be in voting status
    (asserts! (is-eq (get status dispute) STATUS-VOTING) ERR-INVALID-STATUS)

    ;; Voting period must have ended
    (asserts! (> stacks-block-height (get voting-ends-at dispute)) ERR-VOTING-NOT-ENDED)

    ;; Determine outcome
    (let (
      (final-status (if (> uphold-votes reduce-votes)
                      STATUS-REJECTED
                      STATUS-RESOLVED))
      (final-value (if (> uphold-votes reduce-votes)
                     (get original-valuation dispute)
                     (get proposed-valuation dispute)))
    )
      ;; Update dispute with resolution
      (map-set disputes
        { dispute-id: dispute-id }
        (merge dispute {
          status: final-status,
          final-valuation: final-value
        })
      )

      (ok { status: final-status, final-valuation: final-value })
    )
  )
)

;; Withdraw treasury funds (owner only)
(define-public (withdraw-treasury (amount uint) (recipient principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-ZERO-AMOUNT)
    (asserts! (<= amount (var-get treasury-balance)) ERR-INSUFFICIENT-STAKE)

    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (var-set treasury-balance (- (var-get treasury-balance) amount))

    (ok amount)
  )
)

;; Update protocol fee (owner only)
(define-public (set-protocol-fee (new-fee-bps uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-fee-bps u1000) ERR-INVALID-VALUATION) ;; Max 10%

    (var-set protocol-fee-bps new-fee-bps)
    (ok new-fee-bps)
  )
)

;; ==========================================
;; READ-ONLY FUNCTIONS
;; ==========================================

;; Get dispute details
(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

;; Get evidence for a dispute
(define-read-only (get-evidence (dispute-id uint) (evidence-index uint))
  (map-get? evidence { dispute-id: dispute-id, evidence-index: evidence-index })
)

;; Get validator information
(define-read-only (get-validator (validator principal))
  (map-get? validators { validator: validator })
)

;; Get validator vote for a dispute
(define-read-only (get-validator-vote (dispute-id uint) (validator principal))
  (map-get? validator-votes { dispute-id: dispute-id, validator: validator })
)

;; Get property dispute history
(define-read-only (get-property-history (property-id (string-ascii 64)))
  (map-get? property-disputes { property-id: property-id })
)

;; Get current dispute count
(define-read-only (get-dispute-count)
  (var-get dispute-counter)
)

;; Get total active validators
(define-read-only (get-total-validators)
  (var-get total-validators)
)

;; Get protocol fee
(define-read-only (get-protocol-fee)
  (var-get protocol-fee-bps)
)

;; Get treasury balance
(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

;; Check if an address is an active validator
(define-read-only (check-is-validator (address principal))
  (is-active-validator address)
)

;; Get dispute status as string (for clarity)
(define-read-only (get-status-name (status uint))
  (if (is-eq status STATUS-OPEN)
    "open"
    (if (is-eq status STATUS-VOTING)
      "voting"
      (if (is-eq status STATUS-RESOLVED)
        "resolved"
        (if (is-eq status STATUS-REJECTED)
          "rejected"
          "unknown"
        )
      )
    )
  )
)
