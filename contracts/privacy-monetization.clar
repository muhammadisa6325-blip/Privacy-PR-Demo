;; Privacy Monetization Smart Contract
;; Enables strategic monetization of privacy through controlled revelation

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u103))
(define-constant ERR_INVALID_TIER (err u104))

(define-constant BASIC_REVEAL_COST u1000000)    ;; 1 STX
(define-constant PREMIUM_REVEAL_COST u5000000)  ;; 5 STX
(define-constant EXCLUSIVE_REVEAL_COST u10000000) ;; 10 STX

;; Data Variables
(define-data-var total-personas uint u0)
(define-data-var total-reveals uint u0)
(define-data-var platform-treasury uint u0)

;; Data Maps
(define-map personas
  { persona-id: uint }
  {
    owner: principal,
    mystery-level: uint,
    total-earnings: uint,
    fan-count: uint,
    is-active: bool
  }
)

(define-map persona-owners
  { owner: principal }
  { persona-id: uint }
)

(define-map privacy-reveals
  { reveal-id: uint }
  {
    persona-id: uint,
    revealer: principal,
    reveal-tier: uint,
    reveal-content: (string-ascii 500),
    cost-paid: uint,
    timestamp: uint
  }
)

(define-map fan-subscriptions
  { fan: principal, persona-id: uint }
  {
    subscription-tier: uint,
    monthly-fee: uint,
    start-time: uint,
    is-active: bool
  }
)

;; Public Functions

;; Create a new mysterious persona
(define-public (create-persona (mystery-level uint))
  (let
    (
      (persona-id (+ (var-get total-personas) u1))
      (caller tx-sender)
    )
    (asserts! (is-none (map-get? persona-owners { owner: caller })) ERR_ALREADY_EXISTS)
    (asserts! (and (>= mystery-level u1) (<= mystery-level u10)) ERR_INVALID_TIER)
    
    (map-set personas
      { persona-id: persona-id }
      {
        owner: caller,
        mystery-level: mystery-level,
        total-earnings: u0,
        fan-count: u0,
        is-active: true
      }
    )
    
    (map-set persona-owners
      { owner: caller }
      { persona-id: persona-id }
    )
    
    (var-set total-personas persona-id)
    (ok persona-id)
  )
)

;; Strategic revelation of private information
(define-public (make-strategic-reveal 
  (persona-id uint) 
  (reveal-tier uint) 
  (reveal-content (string-ascii 500))
)
  (let
    (
      (persona (unwrap! (map-get? personas { persona-id: persona-id }) ERR_NOT_FOUND))
      (reveal-cost (get-reveal-cost reveal-tier))
      (reveal-id (+ (var-get total-reveals) u1))
    )
    (asserts! (is-eq (get owner persona) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (get is-active persona) ERR_NOT_FOUND)
    (asserts! (and (>= reveal-tier u1) (<= reveal-tier u3)) ERR_INVALID_TIER)
    
    ;; Process payment to contract
    (try! (stx-transfer? reveal-cost tx-sender (as-contract tx-sender)))
    
    ;; Record the reveal
    (map-set privacy-reveals
      { reveal-id: reveal-id }
      {
        persona-id: persona-id,
        revealer: tx-sender,
        reveal-tier: reveal-tier,
        reveal-content: reveal-content,
        cost-paid: reveal-cost,
        timestamp: stacks-block-height
      }
    )
    
    ;; Update persona earnings
    (map-set personas
      { persona-id: persona-id }
      (merge persona {
        total-earnings: (+ (get total-earnings persona) reveal-cost)
      })
    )
    
    ;; Update platform treasury (10% fee)
    (var-set platform-treasury (+ (var-get platform-treasury) (/ reveal-cost u10)))
    (var-set total-reveals reveal-id)
    
    (ok reveal-id)
  )
)

;; Subscribe to a persona for exclusive content
(define-public (subscribe-to-persona (persona-id uint) (monthly-fee uint))
  (let
    (
      (persona (unwrap! (map-get? personas { persona-id: persona-id }) ERR_NOT_FOUND))
      (existing-sub (map-get? fan-subscriptions { fan: tx-sender, persona-id: persona-id }))
    )
    (asserts! (get is-active persona) ERR_NOT_FOUND)
    (asserts! (is-none existing-sub) ERR_ALREADY_EXISTS)
    (asserts! (> monthly-fee u0) ERR_INSUFFICIENT_PAYMENT)
    
    ;; Process initial subscription payment
    (try! (stx-transfer? monthly-fee tx-sender (get owner persona)))
    
    ;; Create subscription
    (map-set fan-subscriptions
      { fan: tx-sender, persona-id: persona-id }
      {
        subscription-tier: u1,
        monthly-fee: monthly-fee,
        start-time: stacks-block-height,
        is-active: true
      }
    )
    
    ;; Update persona fan count
    (map-set personas
      { persona-id: persona-id }
      (merge persona {
        fan-count: (+ (get fan-count persona) u1)
      })
    )
    
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-persona (persona-id uint))
  (map-get? personas { persona-id: persona-id })
)

(define-read-only (get-persona-by-owner (owner principal))
  (match (map-get? persona-owners { owner: owner })
    owner-info (map-get? personas { persona-id: (get persona-id owner-info) })
    none
  )
)

(define-read-only (get-reveal (reveal-id uint))
  (map-get? privacy-reveals { reveal-id: reveal-id })
)

(define-read-only (get-subscription (fan principal) (persona-id uint))
  (map-get? fan-subscriptions { fan: fan, persona-id: persona-id })
)

(define-read-only (get-total-personas)
  (var-get total-personas)
)

(define-read-only (get-total-reveals)
  (var-get total-reveals)
)

(define-read-only (get-platform-treasury)
  (var-get platform-treasury)
)

;; Private Functions

(define-private (get-reveal-cost (tier uint))
  (if (is-eq tier u1)
    BASIC_REVEAL_COST
    (if (is-eq tier u2)
      PREMIUM_REVEAL_COST
      EXCLUSIVE_REVEAL_COST
    )
  )
)

