;; Water Vendor Payments Smart Contract
;; Manages transparent water delivery transactions with escrow payments and delivery confirmation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-already-registered (err u105))
(define-constant err-not-vendor (err u106))
(define-constant err-insufficient-funds (err u107))
(define-constant err-invalid-quantity (err u108))
(define-constant err-contract-paused (err u109))
(define-constant err-delivery-timeout (err u110))
(define-constant err-invalid-price (err u111))

;; Order status constants
(define-constant status-pending "pending")
(define-constant status-accepted "accepted")
(define-constant status-delivered "delivered")
(define-constant status-cancelled "cancelled")
(define-constant status-disputed "disputed")

;; Time constants (in blocks)
(define-constant delivery-timeout-blocks u144) ;; ~24 hours
(define-constant dispute-window-blocks u1008) ;; ~7 days

;; Data Variables
(define-data-var order-nonce uint u0)
(define-data-var contract-paused bool false)
(define-data-var total-orders uint u0)
(define-data-var total-volume uint u0)
(define-data-var platform-fee-percentage uint u2) ;; 2% platform fee

;; Data Maps

;; Vendor registry with profile and performance metrics
(define-map vendors
  principal
  {
    registered-at: uint,
    price-per-unit: uint,
    business-name: (string-ascii 100),
    service-area: (string-ascii 200),
    total-deliveries: uint,
    successful-deliveries: uint,
    total-earned: uint,
    available-balance: uint,
    is-active: bool
  }
)

;; Order details
(define-map orders
  uint
  {
    order-id: uint,
    customer: principal,
    vendor: principal,
    quantity: uint,
    total-amount: uint,
    delivery-address: (string-ascii 200),
    status: (string-ascii 20),
    created-at: uint,
    accepted-at: (optional uint),
    delivered-at: (optional uint),
    cancelled-at: (optional uint)
  }
)

;; Customer order history tracking
(define-map customer-orders
  principal
  {
    total-orders: uint,
    total-spent: uint,
    active-orders: (list 100 uint)
  }
)

;; Vendor order tracking
(define-map vendor-orders
  principal
  {
    pending-orders: (list 100 uint),
    completed-orders: uint
  }
)

;; Dispute records
(define-map disputes
  uint
  {
    order-id: uint,
    filed-by: principal,
    filed-at: uint,
    reason: (string-ascii 500),
    resolved: bool,
    resolution: (optional (string-ascii 500))
  }
)

;; Payment escrow tracking
(define-map escrow-balances
  uint
  uint
)

;; Private Functions

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percentage)) u100)
)

(define-private (calculate-vendor-payment (amount uint))
  (- amount (calculate-platform-fee amount))
)

(define-private (add-to-list (item uint) (current-list (list 100 uint)))
  (unwrap-panic (as-max-len? (append current-list item) u100))
)

(define-private (remove-from-list (item uint) (current-list (list 100 uint)))
  (filter is-not-match current-list)
)

(define-private (is-not-match (list-item uint))
  true
)

;; Read-Only Functions

(define-read-only (get-vendor (vendor-address principal))
  (ok (map-get? vendors vendor-address))
)

(define-read-only (get-order (order-id uint))
  (ok (map-get? orders order-id))
)

(define-read-only (get-customer-stats (customer principal))
  (ok (map-get? customer-orders customer))
)

(define-read-only (get-vendor-stats (vendor-address principal))
  (ok (map-get? vendor-orders vendor-address))
)

(define-read-only (get-dispute (order-id uint))
  (ok (map-get? disputes order-id))
)

(define-read-only (get-contract-stats)
  (ok {
    total-orders: (var-get total-orders),
    total-volume: (var-get total-volume),
    is-paused: (var-get contract-paused),
    platform-fee: (var-get platform-fee-percentage)
  })
)

(define-read-only (get-escrow-balance (order-id uint))
  (ok (map-get? escrow-balances order-id))
)

(define-read-only (is-vendor (address principal))
  (ok (is-some (map-get? vendors address)))
)

(define-read-only (get-order-status (order-id uint))
  (match (map-get? orders order-id)
    order (ok (get status order))
    err-not-found
  )
)

(define-read-only (calculate-vendor-reputation (vendor-address principal))
  (match (map-get? vendors vendor-address)
    vendor-data
    (if (> (get total-deliveries vendor-data) u0)
      (ok (/ (* (get successful-deliveries vendor-data) u100) (get total-deliveries vendor-data)))
      (ok u0)
    )
    err-not-found
  )
)

;; Public Functions

(define-public (register-vendor (price-per-unit uint) (business-name (string-ascii 100)) (service-area (string-ascii 200)))
  (begin
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (is-none (map-get? vendors tx-sender)) err-already-registered)
    (asserts! (> price-per-unit u0) err-invalid-price)
    
    (map-set vendors tx-sender {
      registered-at: burn-block-height,
      price-per-unit: price-per-unit,
      business-name: business-name,
      service-area: service-area,
      total-deliveries: u0,
      successful-deliveries: u0,
      total-earned: u0,
      available-balance: u0,
      is-active: true
    })
    
    (map-set vendor-orders tx-sender {
      pending-orders: (list),
      completed-orders: u0
    })
    
    (ok true)
  )
)

(define-public (update-vendor-price (new-price uint))
  (let
    (
      (vendor-data (unwrap! (map-get? vendors tx-sender) err-not-vendor))
    )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (> new-price u0) err-invalid-price)
    
    (map-set vendors tx-sender (merge vendor-data { price-per-unit: new-price }))
    (ok true)
  )
)

(define-public (place-order (vendor-address principal) (quantity uint) (delivery-address (string-ascii 200)))
  (let
    (
      (vendor-data (unwrap! (map-get? vendors vendor-address) err-not-vendor))
      (order-id (+ (var-get order-nonce) u1))
      (total-amount (* quantity (get price-per-unit vendor-data)))
      (customer-data (default-to 
        { total-orders: u0, total-spent: u0, active-orders: (list) }
        (map-get? customer-orders tx-sender)
      ))
    )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (get is-active vendor-data) err-not-vendor)
    (asserts! (> quantity u0) err-invalid-quantity)
    (asserts! (> total-amount u0) err-invalid-amount)
    
    ;; Transfer payment to escrow
    (try! (stx-transfer? total-amount tx-sender (as-contract tx-sender)))
    
    ;; Create order
    (map-set orders order-id {
      order-id: order-id,
      customer: tx-sender,
      vendor: vendor-address,
      quantity: quantity,
      total-amount: total-amount,
      delivery-address: delivery-address,
      status: status-pending,
      created-at: burn-block-height,
      accepted-at: none,
      delivered-at: none,
      cancelled-at: none
    })
    
    ;; Update escrow
    (map-set escrow-balances order-id total-amount)
    
    ;; Update customer stats
    (map-set customer-orders tx-sender {
      total-orders: (+ (get total-orders customer-data) u1),
      total-spent: (get total-spent customer-data),
      active-orders: (add-to-list order-id (get active-orders customer-data))
    })
    
    ;; Update vendor pending orders
    (let
      (
        (vendor-order-data (default-to 
          { pending-orders: (list), completed-orders: u0 }
          (map-get? vendor-orders vendor-address)
        ))
      )
      (map-set vendor-orders vendor-address {
        pending-orders: (add-to-list order-id (get pending-orders vendor-order-data)),
        completed-orders: (get completed-orders vendor-order-data)
      })
    )
    
    ;; Update contract stats
    (var-set order-nonce order-id)
    (var-set total-orders (+ (var-get total-orders) u1))
    
    (ok order-id)
  )
)

(define-public (accept-order (order-id uint))
  (let
    (
      (order-data (unwrap! (map-get? orders order-id) err-not-found))
      (vendor-data (unwrap! (map-get? vendors tx-sender) err-not-vendor))
    )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (is-eq (get vendor order-data) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status order-data) status-pending) err-invalid-status)
    
    (map-set orders order-id (merge order-data {
      status: status-accepted,
      accepted-at: (some burn-block-height)
    }))
    
    (ok true)
  )
)

(define-public (confirm-delivery (order-id uint))
  (let
    (
      (order-data (unwrap! (map-get? orders order-id) err-not-found))
      (vendor-data (unwrap! (map-get? vendors (get vendor order-data)) err-not-vendor))
      (customer-data (unwrap! (map-get? customer-orders (get customer order-data)) err-not-found))
      (escrow-amount (unwrap! (map-get? escrow-balances order-id) err-not-found))
      (vendor-payment (calculate-vendor-payment escrow-amount))
      (platform-fee (calculate-platform-fee escrow-amount))
    )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (is-eq (get customer order-data) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status order-data) status-accepted) err-invalid-status)
    
    ;; Update order status
    (map-set orders order-id (merge order-data {
      status: status-delivered,
      delivered-at: (some burn-block-height)
    }))
    
    ;; Release payment to vendor
    (try! (as-contract (stx-transfer? vendor-payment tx-sender (get vendor order-data))))
    
    ;; Transfer platform fee to contract owner
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    
    ;; Clear escrow
    (map-delete escrow-balances order-id)
    
    ;; Update vendor stats
    (map-set vendors (get vendor order-data) (merge vendor-data {
      total-deliveries: (+ (get total-deliveries vendor-data) u1),
      successful-deliveries: (+ (get successful-deliveries vendor-data) u1),
      total-earned: (+ (get total-earned vendor-data) vendor-payment),
      available-balance: (+ (get available-balance vendor-data) vendor-payment)
    }))
    
    ;; Update customer stats
    (map-set customer-orders (get customer order-data) (merge customer-data {
      total-spent: (+ (get total-spent customer-data) (get total-amount order-data))
    }))
    
    ;; Update contract volume
    (var-set total-volume (+ (var-get total-volume) escrow-amount))
    
    (ok true)
  )
)

(define-public (cancel-order (order-id uint))
  (let
    (
      (order-data (unwrap! (map-get? orders order-id) err-not-found))
      (escrow-amount (unwrap! (map-get? escrow-balances order-id) err-not-found))
    )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (is-eq (get customer order-data) tx-sender) err-unauthorized)
    (asserts! (or 
      (is-eq (get status order-data) status-pending)
      (is-eq (get status order-data) status-accepted)
    ) err-invalid-status)
    
    ;; Refund customer
    (try! (as-contract (stx-transfer? escrow-amount tx-sender (get customer order-data))))
    
    ;; Update order status
    (map-set orders order-id (merge order-data {
      status: status-cancelled,
      cancelled-at: (some burn-block-height)
    }))
    
    ;; Clear escrow
    (map-delete escrow-balances order-id)
    
    (ok true)
  )
)

(define-public (file-dispute (order-id uint) (reason (string-ascii 500)))
  (let
    (
      (order-data (unwrap! (map-get? orders order-id) err-not-found))
    )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (or 
      (is-eq tx-sender (get customer order-data))
      (is-eq tx-sender (get vendor order-data))
    ) err-unauthorized)
    (asserts! (is-eq (get status order-data) status-accepted) err-invalid-status)
    
    (map-set orders order-id (merge order-data {
      status: status-disputed
    }))
    
    (map-set disputes order-id {
      order-id: order-id,
      filed-by: tx-sender,
      filed-at: burn-block-height,
      reason: reason,
      resolved: false,
      resolution: none
    })
    
    (ok true)
  )
)

(define-public (resolve-dispute (order-id uint) (refund-customer bool) (resolution-note (string-ascii 500)))
  (let
    (
      (order-data (unwrap! (map-get? orders order-id) err-not-found))
      (dispute-data (unwrap! (map-get? disputes order-id) err-not-found))
      (escrow-amount (unwrap! (map-get? escrow-balances order-id) err-not-found))
      (vendor-data (unwrap! (map-get? vendors (get vendor order-data)) err-not-vendor))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status order-data) status-disputed) err-invalid-status)
    (asserts! (not (get resolved dispute-data)) err-invalid-status)
    
    (if refund-customer
      (begin
        ;; Refund customer
        (try! (as-contract (stx-transfer? escrow-amount tx-sender (get customer order-data))))
        (map-set orders order-id (merge order-data { status: status-cancelled }))
      )
      (begin
        ;; Pay vendor
        (let
          (
            (vendor-payment (calculate-vendor-payment escrow-amount))
            (platform-fee (calculate-platform-fee escrow-amount))
          )
          (try! (as-contract (stx-transfer? vendor-payment tx-sender (get vendor order-data))))
          (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
          (map-set orders order-id (merge order-data { status: status-delivered }))
          
          ;; Update vendor stats
          (map-set vendors (get vendor order-data) (merge vendor-data {
            successful-deliveries: (+ (get successful-deliveries vendor-data) u1),
            total-earned: (+ (get total-earned vendor-data) vendor-payment)
          }))
        )
      )
    )
    
    ;; Update dispute
    (map-set disputes order-id (merge dispute-data {
      resolved: true,
      resolution: (some resolution-note)
    }))
    
    ;; Clear escrow
    (map-delete escrow-balances order-id)
    
    (ok true)
  )
)

(define-public (withdraw-earnings (amount uint))
  (let
    (
      (vendor-data (unwrap! (map-get? vendors tx-sender) err-not-vendor))
    )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (<= amount (get available-balance vendor-data)) err-insufficient-funds)
    (asserts! (> amount u0) err-invalid-amount)
    
    ;; Transfer funds
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    ;; Update vendor balance
    (map-set vendors tx-sender (merge vendor-data {
      available-balance: (- (get available-balance vendor-data) amount)
    }))
    
    (ok true)
  )
)

(define-public (toggle-vendor-status)
  (let
    (
      (vendor-data (unwrap! (map-get? vendors tx-sender) err-not-vendor))
    )
    (map-set vendors tx-sender (merge vendor-data {
      is-active: (not (get is-active vendor-data))
    }))
    (ok true)
  )
)

(define-public (update-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u10) err-invalid-amount) ;; Max 10%
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)

(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok true)
  )
)

