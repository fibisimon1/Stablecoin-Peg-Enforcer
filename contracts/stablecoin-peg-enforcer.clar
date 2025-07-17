(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_COLLATERAL (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_PEG_BROKEN (err u103))
(define-constant ERR_LIQUIDATION_REQUIRED (err u104))
(define-constant ERR_INSUFFICIENT_BALANCE (err u105))
(define-constant ERR_ORACLE_STALE (err u106))

(define-constant CONTRACT_OWNER tx-sender)
(define-constant PEG_PRICE u1000000)
(define-constant MIN_COLLATERAL_RATIO u150)
(define-constant LIQUIDATION_THRESHOLD u120)
(define-constant STABILITY_FEE u5)
(define-constant MAX_ORACLE_AGE u100)

(define-fungible-token stable-token)

(define-data-var oracle-price uint PEG_PRICE)
(define-data-var oracle-timestamp uint u0)
(define-data-var total-collateral uint u0)
(define-data-var total-debt uint u0)
(define-data-var emergency-pause bool false)
(define-data-var stability-pool uint u0)

(define-map user-positions 
  principal 
  {
    collateral: uint,
    debt: uint,
    last-update: uint
  }
)

(define-map authorized-oracles principal bool)

(define-read-only (get-contract-owner)
  CONTRACT_OWNER
)

(define-read-only (get-oracle-price)
  (var-get oracle-price)
)

(define-read-only (get-peg-price)
  PEG_PRICE
)

(define-read-only (get-total-collateral)
  (var-get total-collateral)
)

(define-read-only (get-total-debt)
  (var-get total-debt)
)

(define-read-only (get-user-position (user principal))
  (default-to 
    {collateral: u0, debt: u0, last-update: u0}
    (map-get? user-positions user)
  )
)

(define-read-only (get-collateral-ratio (user principal))
  (let ((position (get-user-position user)))
    (if (> (get debt position) u0)
      (/ (* (get collateral position) (var-get oracle-price)) (* (get debt position) u100))
      u0
    )
  )
)

(define-read-only (is-liquidatable (user principal))
  (let ((ratio (get-collateral-ratio user)))
    (and (> ratio u0) (< ratio LIQUIDATION_THRESHOLD))
  )
)

(define-read-only (calculate-max-mint (collateral-amount uint))
  (/ (* collateral-amount (var-get oracle-price)) (* MIN_COLLATERAL_RATIO u100))
)

(define-read-only (is-oracle-fresh)
  (< (- burn-block-height (var-get oracle-timestamp)) MAX_ORACLE_AGE)
)

(define-read-only (get-stability-pool)
  (var-get stability-pool)
)

(define-private (update-position (user principal) (collateral uint) (debt uint))
  (map-set user-positions user 
    {
      collateral: collateral,
      debt: debt,
      last-update: burn-block-height
    }
  )
)

(define-private (charge-stability-fee (user principal))
  (let (
    (position (get-user-position user))
    (blocks-passed (- burn-block-height (get last-update position)))
    (fee-amount (/ (* (get debt position) STABILITY_FEE blocks-passed) (* u365 u144 u100)))
  )
    (if (> fee-amount u0)
      (update-position user 
        (get collateral position)
        (+ (get debt position) fee-amount)
      )
      true
    )
  )
)

(define-public (authorize-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (ok (map-set authorized-oracles oracle true))
  )
)

(define-public (revoke-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (ok (map-delete authorized-oracles oracle))
  )
)

(define-public (update-oracle-price (new-price uint))
  (begin
    (asserts! (default-to false (map-get? authorized-oracles tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (> new-price u0) ERR_INVALID_AMOUNT)
    (var-set oracle-price new-price)
    (var-set oracle-timestamp burn-block-height)
    (ok new-price)
  )
)

(define-public (toggle-emergency-pause)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set emergency-pause (not (var-get emergency-pause)))
    (ok (var-get emergency-pause))
  )
)

(define-public (deposit-collateral (amount uint))
  (let ((position (get-user-position tx-sender)))
    (asserts! (not (var-get emergency-pause)) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set total-collateral (+ (var-get total-collateral) amount))
    (update-position tx-sender 
      (+ (get collateral position) amount)
      (get debt position)
    )
    (ok amount)
  )
)

(define-public (withdraw-collateral (amount uint))
  (let (
    (position (get-user-position tx-sender))
    (new-collateral (- (get collateral position) amount))
    (current-debt (get debt position))
  )
    (asserts! (not (var-get emergency-pause)) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= (get collateral position) amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (is-oracle-fresh) ERR_ORACLE_STALE)
    
    (if (> current-debt u0)
      (asserts! 
        (>= (/ (* new-collateral (var-get oracle-price)) (* current-debt u100)) MIN_COLLATERAL_RATIO)
        ERR_INSUFFICIENT_COLLATERAL
      )
      true
    )
    
    (charge-stability-fee tx-sender)
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (var-set total-collateral (- (var-get total-collateral) amount))
    (update-position tx-sender new-collateral current-debt)
    (ok amount)
  )
)

(define-public (mint-stable (amount uint))
  (let (
    (position (get-user-position tx-sender))
    (max-mintable (calculate-max-mint (get collateral position)))
    (new-debt (+ (get debt position) amount))
  )
    (asserts! (not (var-get emergency-pause)) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (is-oracle-fresh) ERR_ORACLE_STALE)
    (asserts! (<= new-debt max-mintable) ERR_INSUFFICIENT_COLLATERAL)
    
    (charge-stability-fee tx-sender)
    (try! (ft-mint? stable-token amount tx-sender))
    (var-set total-debt (+ (var-get total-debt) amount))
    (update-position tx-sender (get collateral position) new-debt)
    (ok amount)
  )
)

(define-public (burn-stable (amount uint))
  (let ((position (get-user-position tx-sender)))
    (asserts! (not (var-get emergency-pause)) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= (get debt position) amount) ERR_INSUFFICIENT_BALANCE)
    
    (charge-stability-fee tx-sender)
    (try! (ft-burn? stable-token amount tx-sender))
    (var-set total-debt (- (var-get total-debt) amount))
    (update-position tx-sender 
      (get collateral position)
      (- (get debt position) amount)
    )
    (ok amount)
  )
)

(define-public (liquidate-position (user principal))
  (let (
    (position (get-user-position user))
    (collateral-value (/ (* (get collateral position) (var-get oracle-price)) u100))
    (liquidation-reward (/ collateral-value u10))
  )
    (asserts! (not (var-get emergency-pause)) ERR_UNAUTHORIZED)
    (asserts! (is-oracle-fresh) ERR_ORACLE_STALE)
    (asserts! (is-liquidatable user) ERR_LIQUIDATION_REQUIRED)
    
    (var-set total-collateral (- (var-get total-collateral) (get collateral position)))
    (var-set total-debt (- (var-get total-debt) (get debt position)))
    (var-set stability-pool (+ (var-get stability-pool) (- (get collateral position) liquidation-reward)))
    
    (try! (as-contract (stx-transfer? liquidation-reward tx-sender tx-sender)))
    (update-position user u0 u0)
    (ok liquidation-reward)
  )
)

(define-public (contribute-to-stability-pool (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set stability-pool (+ (var-get stability-pool) amount))
    (ok amount)
  )
)

(define-public (peg-enforcement-buy (amount uint))
  (let ((current-price (var-get oracle-price)))
    (asserts! (not (var-get emergency-pause)) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (< current-price PEG_PRICE) ERR_PEG_BROKEN)
    
    (try! (ft-burn? stable-token amount tx-sender))
    (let ((stx-reward (/ (* amount current-price) u100)))
      (try! (as-contract (stx-transfer? stx-reward tx-sender tx-sender)))
      (ok stx-reward)
    )
  )
)

(define-public (peg-enforcement-sell (amount uint))
  (let ((current-price (var-get oracle-price)))
    (asserts! (not (var-get emergency-pause)) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> current-price PEG_PRICE) ERR_PEG_BROKEN)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (let ((token-reward (/ (* amount u100) current-price)))
      (try! (ft-mint? stable-token token-reward tx-sender))
      (ok token-reward)
    )
  )
)
