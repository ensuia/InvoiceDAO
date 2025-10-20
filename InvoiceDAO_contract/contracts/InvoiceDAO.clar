;; title: InvoiceDAO
;; version: 1.0.0
;; summary: A community-governed invoicing platform with dispute resolution and escrow services
;; description: This contract enables users to create invoices, hold payments in escrow,
;;              and resolve disputes through community governance voting.

;; traits
;;

;; token definitions
;;

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-already-voted (err u106))
(define-constant err-dispute-not-active (err u107))
(define-constant err-invalid-amount (err u108))
(define-constant err-self-dispute (err u109))

;; Invoice statuses
(define-constant STATUS-PENDING u1)
(define-constant STATUS-PAID u2)
(define-constant STATUS-COMPLETED u3)
(define-constant STATUS-DISPUTED u4)
(define-constant STATUS-CANCELLED u5)

;; Dispute resolution
(define-constant VOTING-PERIOD u144) ;; ~24 hours in blocks
(define-constant MIN-VOTES-REQUIRED u3)

;; data vars
;;
(define-data-var invoice-nonce uint u0)
(define-data-var dispute-nonce uint u0)
(define-data-var platform-fee-percentage uint u2) ;; 2% platform fee

;; data maps
;;

;; Invoice structure
(define-map invoices
  uint
  {
    creator: principal,
    payer: principal,
    amount: uint,
    description: (string-utf8 256),
    status: uint,
    created-at: uint,
    paid-at: (optional uint),
    completed-at: (optional uint),
    dispute-id: (optional uint)
  }
)

;; Escrow holdings
(define-map escrow
  uint
  {
    amount: uint,
    locked: bool
  }
)

;; Dispute structure
(define-map disputes
  uint
  {
    invoice-id: uint,
    initiator: principal,
    reason: (string-utf8 256),
    created-at: uint,
    votes-for-creator: uint,
    votes-for-payer: uint,
    resolved: bool,
    resolution-block: (optional uint),
    winner: (optional principal)
  }
)

;; Track votes per dispute per voter
(define-map dispute-votes
  { dispute-id: uint, voter: principal }
  { voted-for: principal }
)

;; Governance token balance (simple representation)
(define-map governance-power
  principal
  uint
)

;; public functions
;;

;; Initialize governance power for a user (simplified - in production would use SIP-010 token)
(define-public (register-voter (voting-power uint))
  (begin
    (asserts! (is-none (map-get? governance-power tx-sender)) err-already-exists)
    (ok (map-set governance-power tx-sender voting-power))
  )
)

;; Create a new invoice
(define-public (create-invoice (payer principal) (amount uint) (description (string-utf8 256)))
  (let
    (
      (invoice-id (+ (var-get invoice-nonce) u1))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (not (is-eq tx-sender payer)) err-self-dispute)

    (map-set invoices invoice-id
      {
        creator: tx-sender,
        payer: payer,
        amount: amount,
        description: description,
        status: STATUS-PENDING,
        created-at: block-height,
        paid-at: none,
        completed-at: none,
        dispute-id: none
      }
    )

    (var-set invoice-nonce invoice-id)
    (ok invoice-id)
  )
)

;; Pay an invoice (funds go into escrow)
(define-public (pay-invoice (invoice-id uint))
  (let
    (
      (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
      (amount (get amount invoice))
    )
    (asserts! (is-eq tx-sender (get payer invoice)) err-unauthorized)
    (asserts! (is-eq (get status invoice) STATUS-PENDING) err-invalid-status)

    ;; Transfer funds to contract (escrow)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

    ;; Update invoice status
    (map-set invoices invoice-id
      (merge invoice {
        status: STATUS-PAID,
        paid-at: (some block-height)
      })
    )

    ;; Set escrow
    (map-set escrow invoice-id {
      amount: amount,
      locked: false
    })

    (ok true)
  )
)

;; Release payment from escrow to invoice creator (called by payer when satisfied)
(define-public (complete-invoice (invoice-id uint))
  (let
    (
      (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
      (escrow-data (unwrap! (map-get? escrow invoice-id) err-not-found))
      (creator (get creator invoice))
      (amount (get amount escrow-data))
      (platform-fee (/ (* amount (var-get platform-fee-percentage)) u100))
      (creator-amount (- amount platform-fee))
    )
    (asserts! (is-eq tx-sender (get payer invoice)) err-unauthorized)
    (asserts! (is-eq (get status invoice) STATUS-PAID) err-invalid-status)
    (asserts! (not (get locked escrow-data)) err-invalid-status)

    ;; Transfer funds from contract to creator (minus platform fee)
    (try! (as-contract (stx-transfer? creator-amount tx-sender creator)))
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))

    ;; Update invoice status
    (map-set invoices invoice-id
      (merge invoice {
        status: STATUS-COMPLETED,
        completed-at: (some block-height)
      })
    )

    ;; Remove from escrow
    (map-delete escrow invoice-id)

    (ok true)
  )
)

;; Initiate a dispute
(define-public (create-dispute (invoice-id uint) (reason (string-utf8 256)))
  (let
    (
      (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
      (escrow-data (unwrap! (map-get? escrow invoice-id) err-not-found))
      (dispute-id (+ (var-get dispute-nonce) u1))
    )
    ;; Only creator or payer can dispute
    (asserts! (or
      (is-eq tx-sender (get creator invoice))
      (is-eq tx-sender (get payer invoice))
    ) err-unauthorized)

    (asserts! (is-eq (get status invoice) STATUS-PAID) err-invalid-status)

    ;; Lock escrow
    (map-set escrow invoice-id
      (merge escrow-data { locked: true })
    )

    ;; Create dispute
    (map-set disputes dispute-id
      {
        invoice-id: invoice-id,
        initiator: tx-sender,
        reason: reason,
        created-at: block-height,
        votes-for-creator: u0,
        votes-for-payer: u0,
        resolved: false,
        resolution-block: none,
        winner: none
      }
    )

    ;; Update invoice
    (map-set invoices invoice-id
      (merge invoice {
        status: STATUS-DISPUTED,
        dispute-id: (some dispute-id)
      })
    )

    (var-set dispute-nonce dispute-id)
    (ok dispute-id)
  )
)

;; Vote on a dispute (true = vote for creator, false = vote for payer)
(define-public (vote-on-dispute (dispute-id uint) (vote-for-creator bool))
  (let
    (
      (dispute (unwrap! (map-get? disputes dispute-id) err-not-found))
      (voter-power (default-to u0 (map-get? governance-power tx-sender)))
      (vote-key { dispute-id: dispute-id, voter: tx-sender })
    )
    (asserts! (> voter-power u0) err-unauthorized)
    (asserts! (not (get resolved dispute)) err-dispute-not-active)
    (asserts! (is-none (map-get? dispute-votes vote-key)) err-already-voted)

    ;; Check voting period hasn't expired
    (asserts! (< block-height (+ (get created-at dispute) VOTING-PERIOD)) err-dispute-not-active)

    ;; Record vote
    (map-set dispute-votes vote-key
      { voted-for: (if vote-for-creator (get creator (unwrap! (map-get? invoices (get invoice-id dispute)) err-not-found)) (get payer (unwrap! (map-get? invoices (get invoice-id dispute)) err-not-found))) }
    )

    ;; Update vote counts
    (if vote-for-creator
      (map-set disputes dispute-id
        (merge dispute {
          votes-for-creator: (+ (get votes-for-creator dispute) voter-power)
        })
      )
      (map-set disputes dispute-id
        (merge dispute {
          votes-for-payer: (+ (get votes-for-payer dispute) voter-power)
        })
      )
    )

    (ok true)
  )
)

;; Resolve dispute based on votes
(define-public (resolve-dispute (dispute-id uint))
  (let
    (
      (dispute (unwrap! (map-get? disputes dispute-id) err-not-found))
      (invoice (unwrap! (map-get? invoices (get invoice-id dispute)) err-not-found))
      (escrow-data (unwrap! (map-get? escrow (get invoice-id dispute)) err-not-found))
      (votes-creator (get votes-for-creator dispute))
      (votes-payer (get votes-for-payer dispute))
      (total-votes (+ votes-creator votes-payer))
      (amount (get amount escrow-data))
      (platform-fee (/ (* amount (var-get platform-fee-percentage)) u100))
      (net-amount (- amount platform-fee))
    )
    (asserts! (not (get resolved dispute)) err-dispute-not-active)
    (asserts! (>= total-votes MIN-VOTES-REQUIRED) err-invalid-status)

    ;; Check if voting period has ended
    (asserts! (>= block-height (+ (get created-at dispute) VOTING-PERIOD)) err-dispute-not-active)

    ;; Determine winner and transfer funds
    (let
      (
        (winner (if (> votes-creator votes-payer)
                    (get creator invoice)
                    (get payer invoice)))
      )

      ;; Transfer funds to winner
      (try! (as-contract (stx-transfer? net-amount tx-sender winner)))
      (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))

      ;; Mark dispute as resolved
      (map-set disputes dispute-id
        (merge dispute {
          resolved: true,
          resolution-block: (some block-height),
          winner: (some winner)
        })
      )

      ;; Update invoice
      (map-set invoices (get invoice-id dispute)
        (merge invoice {
          status: STATUS-COMPLETED,
          completed-at: (some block-height)
        })
      )

      ;; Remove from escrow
      (map-delete escrow (get invoice-id dispute))

      (ok winner)
    )
  )
)

;; Cancel an unpaid invoice (only creator can cancel)
(define-public (cancel-invoice (invoice-id uint))
  (let
    (
      (invoice (unwrap! (map-get? invoices invoice-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator invoice)) err-unauthorized)
    (asserts! (is-eq (get status invoice) STATUS-PENDING) err-invalid-status)

    (map-set invoices invoice-id
      (merge invoice {
        status: STATUS-CANCELLED
      })
    )

    (ok true)
  )
)

;; Update platform fee (only contract owner)
(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u10) err-invalid-amount) ;; Max 10% fee
    (ok (var-set platform-fee-percentage new-fee))
  )
)

;; read only functions
;;

;; Get invoice details
(define-read-only (get-invoice (invoice-id uint))
  (ok (map-get? invoices invoice-id))
)

;; Get dispute details
(define-read-only (get-dispute (dispute-id uint))
  (ok (map-get? disputes dispute-id))
)

;; Get escrow details
(define-read-only (get-escrow (invoice-id uint))
  (ok (map-get? escrow invoice-id))
)

;; Get voter's governance power
(define-read-only (get-voting-power (voter principal))
  (ok (default-to u0 (map-get? governance-power voter)))
)

;; Check if user has voted on a dispute
(define-read-only (has-voted (dispute-id uint) (voter principal))
  (ok (is-some (map-get? dispute-votes { dispute-id: dispute-id, voter: voter })))
)

;; Get current platform fee
(define-read-only (get-platform-fee)
  (ok (var-get platform-fee-percentage))
)

;; Get total number of invoices created
(define-read-only (get-invoice-count)
  (ok (var-get invoice-nonce))
)

;; Get total number of disputes created
(define-read-only (get-dispute-count)
  (ok (var-get dispute-nonce))
)

;; private functions
;;
