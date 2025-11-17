;; RouteFi - Tokenized Shipping Routes Smart Contract
;; Stake-based route access management system

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-stake (err u103))
(define-constant err-route-inactive (err u104))
(define-constant err-insufficient-capacity (err u105))
(define-constant err-stake-locked (err u106))
(define-constant err-unauthorized (err u107))
(define-constant err-invalid-parameters (err u108))
(define-constant err-no-stake (err u109))
(define-constant err-contract-paused (err u110))
(define-constant err-already-staked (err u111))
(define-constant err-no-rewards (err u112))

;; Data Variables
(define-data-var contract-paused bool false)
(define-data-var route-nonce uint u0)
(define-data-var total-routes uint u0)
(define-data-var total-staked uint u0)
(define-data-var reward-pool uint u0)

;; Data Maps

;; Route registry with complete metadata
(define-map routes
  { route-id: uint }
  {
    owner: principal,
    origin: (string-ascii 50),
    destination: (string-ascii 50),
    total-capacity: uint,
    used-capacity: uint,
    min-stake: uint,
    lock-period: uint,
    active: bool,
    created-at: uint,
    total-stakers: uint,
    accumulated-rewards: uint
  }
)

;; User stakes per route
(define-map user-stakes
  { user: principal, route-id: uint }
  {
    amount: uint,
    staked-at: uint,
    unlock-height: uint,
    capacity-allocated: uint,
    rewards-claimed: uint
  }
)

;; User total stakes across all routes
(define-map user-total-stakes
  { user: principal }
  { total-amount: uint, active-routes: uint }
)

;; Route stake totals
(define-map route-stake-totals
  { route-id: uint }
  { total-staked: uint, total-capacity-allocated: uint }
)

;; Route access permissions
(define-map route-access
  { user: principal, route-id: uint }
  { has-access: bool, granted-at: uint, expires-at: uint }
)

;; Reward tracking per user per route
(define-map pending-rewards
  { user: principal, route-id: uint }
  { amount: uint }
)

;; Admin roles
(define-map admins
  { admin: principal }
  { authorized: bool }
)

;; Read-only functions

(define-read-only (get-route (route-id uint))
  (map-get? routes { route-id: route-id })
)

(define-read-only (get-user-stake (user principal) (route-id uint))
  (map-get? user-stakes { user: user, route-id: route-id })
)

(define-read-only (get-user-total-stakes (user principal))
  (map-get? user-total-stakes { user: user })
)

(define-read-only (get-route-stake-total (route-id uint))
  (map-get? route-stake-totals { route-id: route-id })
)

(define-read-only (get-route-access (user principal) (route-id uint))
  (map-get? route-access { user: user, route-id: route-id })
)

(define-read-only (get-pending-rewards (user principal) (route-id uint))
  (default-to { amount: u0 }
    (map-get? pending-rewards { user: user, route-id: route-id }))
)

(define-read-only (get-contract-stats)
  (ok {
    total-routes: (var-get total-routes),
    total-staked: (var-get total-staked),
    reward-pool: (var-get reward-pool),
    paused: (var-get contract-paused)
  })
)

(define-read-only (is-admin (user principal))
  (default-to false
    (get authorized (map-get? admins { admin: user })))
)

(define-read-only (is-contract-paused)
  (var-get contract-paused)
)

(define-read-only (get-route-availability (route-id uint))
  (let
    (
      (route (unwrap! (get-route route-id) (err err-not-found)))
      (stake-total (default-to { total-staked: u0, total-capacity-allocated: u0 }
        (get-route-stake-total route-id)))
    )
    (ok {
      available-capacity: (- (get total-capacity route) (get used-capacity route)),
      total-staked: (get total-staked stake-total),
      min-stake: (get min-stake route),
      active: (get active route)
    })
  )
)

;; Private functions

(define-private (is-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (check-not-paused)
  (ok (asserts! (not (var-get contract-paused)) err-contract-paused))
)

;; Public functions

;; Create a new shipping route
(define-public (create-route
    (origin (string-ascii 50))
    (destination (string-ascii 50))
    (total-capacity uint)
    (min-stake uint)
    (lock-period uint))
  (let
    (
      (new-route-id (+ (var-get route-nonce) u1))
      (current-height burn-block-height)
    )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (> total-capacity u0) err-invalid-parameters)
    (asserts! (> min-stake u0) err-invalid-parameters)
    (asserts! (> lock-period u0) err-invalid-parameters)
    (asserts! (> (len origin) u0) err-invalid-parameters)
    (asserts! (> (len destination) u0) err-invalid-parameters)
    
    (map-set routes
      { route-id: new-route-id }
      {
        owner: tx-sender,
        origin: origin,
        destination: destination,
        total-capacity: total-capacity,
        used-capacity: u0,
        min-stake: min-stake,
        lock-period: lock-period,
        active: true,
        created-at: current-height,
        total-stakers: u0,
        accumulated-rewards: u0
      }
    )
    
    (map-set route-stake-totals
      { route-id: new-route-id }
      { total-staked: u0, total-capacity-allocated: u0 }
    )
    
    (var-set route-nonce new-route-id)
    (var-set total-routes (+ (var-get total-routes) u1))
    
    (ok new-route-id)
  )
)

;; Stake tokens to gain route access
(define-public (stake-for-route (route-id uint) (stake-amount uint) (capacity-needed uint))
  (let
    (
      (route (unwrap! (get-route route-id) err-not-found))
      (existing-stake (get-user-stake tx-sender route-id))
      (stake-total (default-to { total-staked: u0, total-capacity-allocated: u0 }
        (get-route-stake-total route-id)))
      (user-totals (default-to { total-amount: u0, active-routes: u0 }
        (get-user-total-stakes tx-sender)))
      (current-height burn-block-height)
      (unlock-height (+ current-height (get lock-period route)))
    )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (get active route) err-route-inactive)
    (asserts! (>= stake-amount (get min-stake route)) err-insufficient-stake)
    (asserts! (is-none existing-stake) err-already-staked)
    (asserts! (> capacity-needed u0) err-invalid-parameters)
    (asserts! (<= (+ (get used-capacity route) capacity-needed) (get total-capacity route))
      err-insufficient-capacity)
    
    ;; Record user stake
    (map-set user-stakes
      { user: tx-sender, route-id: route-id }
      {
        amount: stake-amount,
        staked-at: current-height,
        unlock-height: unlock-height,
        capacity-allocated: capacity-needed,
        rewards-claimed: u0
      }
    )
    
    ;; Update route stake totals
    (map-set route-stake-totals
      { route-id: route-id }
      {
        total-staked: (+ (get total-staked stake-total) stake-amount),
        total-capacity-allocated: (+ (get total-capacity-allocated stake-total) capacity-needed)
      }
    )
    
    ;; Update route capacity
    (map-set routes
      { route-id: route-id }
      (merge route {
        used-capacity: (+ (get used-capacity route) capacity-needed),
        total-stakers: (+ (get total-stakers route) u1)
      })
    )
    
    ;; Grant access
    (map-set route-access
      { user: tx-sender, route-id: route-id }
      {
        has-access: true,
        granted-at: current-height,
        expires-at: unlock-height
      }
    )
    
    ;; Update user totals
    (map-set user-total-stakes
      { user: tx-sender }
      {
        total-amount: (+ (get total-amount user-totals) stake-amount),
        active-routes: (+ (get active-routes user-totals) u1)
      }
    )
    
    ;; Update global stats
    (var-set total-staked (+ (var-get total-staked) stake-amount))
    
    (ok true)
  )
)

;; Unstake tokens after lock period
(define-public (unstake-from-route (route-id uint))
  (let
    (
      (route (unwrap! (get-route route-id) err-not-found))
      (stake (unwrap! (get-user-stake tx-sender route-id) err-no-stake))
      (stake-total (unwrap! (get-route-stake-total route-id) err-not-found))
      (user-totals (unwrap! (get-user-total-stakes tx-sender) err-no-stake))
      (current-height burn-block-height)
    )
    (asserts! (>= current-height (get unlock-height stake)) err-stake-locked)
    
    ;; Remove user stake
    (map-delete user-stakes { user: tx-sender, route-id: route-id })
    
    ;; Update route stake totals
    (map-set route-stake-totals
      { route-id: route-id }
      {
        total-staked: (- (get total-staked stake-total) (get amount stake)),
        total-capacity-allocated: (- (get total-capacity-allocated stake-total)
          (get capacity-allocated stake))
      }
    )
    
    ;; Update route capacity
    (map-set routes
      { route-id: route-id }
      (merge route {
        used-capacity: (- (get used-capacity route) (get capacity-allocated stake)),
        total-stakers: (- (get total-stakers route) u1)
      })
    )
    
    ;; Revoke access
    (map-delete route-access { user: tx-sender, route-id: route-id })
    
    ;; Update user totals
    (map-set user-total-stakes
      { user: tx-sender }
      {
        total-amount: (- (get total-amount user-totals) (get amount stake)),
        active-routes: (- (get active-routes user-totals) u1)
      }
    )
    
    ;; Update global stats
    (var-set total-staked (- (var-get total-staked) (get amount stake)))
    
    (ok (get amount stake))
  )
)

;; Add rewards to route pool
(define-public (add-route-rewards (route-id uint) (reward-amount uint))
  (let
    (
      (route (unwrap! (get-route route-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner route)) err-unauthorized)
    (asserts! (> reward-amount u0) err-invalid-parameters)
    
    (map-set routes
      { route-id: route-id }
      (merge route {
        accumulated-rewards: (+ (get accumulated-rewards route) reward-amount)
      })
    )
    
    (var-set reward-pool (+ (var-get reward-pool) reward-amount))
    
    (ok true)
  )
)

;; Distribute rewards to a staker
(define-public (distribute-rewards (route-id uint) (recipient principal) (reward-amount uint))
  (let
    (
      (route (unwrap! (get-route route-id) err-not-found))
      (stake (unwrap! (get-user-stake recipient route-id) err-no-stake))
      (current-pending (get-pending-rewards recipient route-id))
    )
    (asserts! (is-eq tx-sender (get owner route)) err-unauthorized)
    (asserts! (> reward-amount u0) err-invalid-parameters)
    
    (map-set pending-rewards
      { user: recipient, route-id: route-id }
      { amount: (+ (get amount current-pending) reward-amount) }
    )
    
    (ok true)
  )
)

;; Claim pending rewards
(define-public (claim-rewards (route-id uint))
  (let
    (
      (pending (get-pending-rewards tx-sender route-id))
      (stake (unwrap! (get-user-stake tx-sender route-id) err-no-stake))
      (reward-amount (get amount pending))
    )
    (asserts! (> reward-amount u0) err-no-rewards)
    
    ;; Update stake record with claimed rewards
    (map-set user-stakes
      { user: tx-sender, route-id: route-id }
      (merge stake {
        rewards-claimed: (+ (get rewards-claimed stake) reward-amount)
      })
    )
    
    ;; Clear pending rewards
    (map-delete pending-rewards { user: tx-sender, route-id: route-id })
    
    ;; Update reward pool
    (var-set reward-pool (- (var-get reward-pool) reward-amount))
    
    (ok reward-amount)
  )
)

;; Update route status
(define-public (set-route-status (route-id uint) (active bool))
  (let
    (
      (route (unwrap! (get-route route-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner route)) err-unauthorized)
    
    (map-set routes
      { route-id: route-id }
      (merge route { active: active })
    )
    
    (ok true)
  )
)

;; Update route parameters
(define-public (update-route-params
    (route-id uint)
    (new-min-stake uint)
    (new-capacity uint))
  (let
    (
      (route (unwrap! (get-route route-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner route)) err-unauthorized)
    (asserts! (> new-min-stake u0) err-invalid-parameters)
    (asserts! (>= new-capacity (get used-capacity route)) err-invalid-parameters)
    
    (map-set routes
      { route-id: route-id }
      (merge route {
        min-stake: new-min-stake,
        total-capacity: new-capacity
      })
    )
    
    (ok true)
  )
)

;; Slash stake for violations
(define-public (slash-stake (route-id uint) (violator principal) (slash-amount uint))
  (let
    (
      (route (unwrap! (get-route route-id) err-not-found))
      (stake (unwrap! (get-user-stake violator route-id) err-no-stake))
      (stake-total (unwrap! (get-route-stake-total route-id) err-not-found))
      (user-totals (unwrap! (get-user-total-stakes violator) err-no-stake))
    )
    (asserts! (is-eq tx-sender (get owner route)) err-unauthorized)
    (asserts! (<= slash-amount (get amount stake)) err-invalid-parameters)
    
    ;; Update stake amount
    (map-set user-stakes
      { user: violator, route-id: route-id }
      (merge stake {
        amount: (- (get amount stake) slash-amount)
      })
    )
    
    ;; Update route stake totals
    (map-set route-stake-totals
      { route-id: route-id }
      {
        total-staked: (- (get total-staked stake-total) slash-amount),
        total-capacity-allocated: (get total-capacity-allocated stake-total)
      }
    )
    
    ;; Update user totals
    (map-set user-total-stakes
      { user: violator }
      {
        total-amount: (- (get total-amount user-totals) slash-amount),
        active-routes: (get active-routes user-totals)
      }
    )
    
    ;; Update global stats
    (var-set total-staked (- (var-get total-staked) slash-amount))
    
    ;; Add slashed amount to route rewards
    (map-set routes
      { route-id: route-id }
      (merge route {
        accumulated-rewards: (+ (get accumulated-rewards route) slash-amount)
      })
    )
    
    (ok slash-amount)
  )
)

;; Emergency pause contract
(define-public (pause-contract)
  (begin
    (asserts! (is-owner) err-owner-only)
    (var-set contract-paused true)
    (ok true)
  )
)

;; Unpause contract
(define-public (unpause-contract)
  (begin
    (asserts! (is-owner) err-owner-only)
    (var-set contract-paused false)
    (ok true)
  )
)

;; Add admin
(define-public (add-admin (new-admin principal))
  (begin
    (asserts! (is-owner) err-owner-only)
    (map-set admins { admin: new-admin } { authorized: true })
    (ok true)
  )
)

;; Remove admin
(define-public (remove-admin (admin principal))
  (begin
    (asserts! (is-owner) err-owner-only)
    (map-delete admins { admin: admin })
    (ok true)
  )
)

;; title: routefi
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

