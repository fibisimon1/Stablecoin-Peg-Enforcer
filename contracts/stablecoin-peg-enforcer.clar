(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_COLLATERAL (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_PEG_BROKEN (err u103))
(define-constant ERR_LIQUIDATION_REQUIRED (err u104))
(define-constant ERR_INSUFFICIENT_BALANCE (err u105))
(define-constant ERR_ORACLE_STALE (err u106))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u107))
(define-constant ERR_VOTING_PERIOD_ENDED (err u108))
(define-constant ERR_ALREADY_VOTED (err u109))
(define-constant ERR_PROPOSAL_NOT_EXECUTABLE (err u110))
(define-constant ERR_FLASH_LOAN_NOT_REPAID (err u111))
(define-constant ERR_CALLBACK_FAILED (err u112))
(define-constant ERR_NO_REWARDS_AVAILABLE (err u113))
(define-constant ERR_REWARD_ALREADY_CLAIMED (err u114))

(define-constant ERR_TRANSFER_NOT_ALLOWED (err u115))
(define-constant ERR_TRANSFER_NOT_FOUND (err u116))
(define-constant ERR_POSITION_EMPTY (err u117))
(define-constant ERR_RECIPIENT_NOT_EMPTY (err u118))

(define-constant CONTRACT_OWNER tx-sender)
(define-constant PEG_PRICE u1000000)
(define-constant MIN_COLLATERAL_RATIO u150)
(define-constant LIQUIDATION_THRESHOLD u120)
(define-constant STABILITY_FEE u5)
(define-constant MAX_ORACLE_AGE u100)
(define-constant VOTING_PERIOD u1008)
(define-constant MIN_PROPOSAL_THRESHOLD u1000000000)
(define-constant FLASH_LOAN_FEE_BPS u9)
(define-constant MAX_FLASH_LOAN_AMOUNT u100000000000)
(define-constant REWARD_RATE_BPS u50)
(define-constant REWARD_THRESHOLD_RATIO u200)
(define-constant REWARD_DISTRIBUTION_INTERVAL u1008)

(define-constant TOKEN_NAME "Stablecoin Peg Enforcer USD")
(define-constant TOKEN_SYMBOL "SPEUSD")
(define-constant TOKEN_DECIMALS u6)

(define-fungible-token stable-token)

(define-data-var oracle-price uint PEG_PRICE)
(define-data-var oracle-timestamp uint u0)
(define-data-var total-collateral uint u0)
(define-data-var total-debt uint u0)
(define-data-var emergency-pause bool false)
(define-data-var stability-pool uint u0)
(define-data-var proposal-nonce uint u0)
(define-data-var governance-min-collateral-ratio uint MIN_COLLATERAL_RATIO)
(define-data-var governance-liquidation-threshold uint LIQUIDATION_THRESHOLD)
(define-data-var governance-stability-fee uint STABILITY_FEE)
(define-data-var total-flash-loan-fees uint u0)
(define-data-var flash-loan-active bool false)
(define-data-var total-rewards-distributed uint u0)
(define-data-var reward-pool uint u0)
(define-data-var last-reward-distribution uint u0)

(define-map user-positions 
  principal 
  {
    collateral: uint,
    debt: uint,
    last-update: uint
  }
)

(define-map authorized-oracles principal bool)

(define-map governance-proposals 
  uint
  {
    proposer: principal,
    parameter-type: (string-ascii 32),
    new-value: uint,
    votes-for: uint,
    votes-against: uint,
    start-block: uint,
    executed: bool
  }
)

(define-map governance-votes
  {proposal-id: uint, voter: principal}
  {vote: bool, voting-power: uint}
)

(define-map user-rewards
  principal
  {
    accumulated-rewards: uint,
    last-claim-block: uint,
    last-reward-block: uint
  }
)

(define-map position-transfer-requests
  {from: principal, to: principal}
  bool
)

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
    (and (> ratio u0) (< ratio (var-get governance-liquidation-threshold)))
  )
)

(define-read-only (calculate-max-mint (collateral-amount uint))
  (/ (* collateral-amount (var-get oracle-price)) (* (var-get governance-min-collateral-ratio) u100))
)

(define-read-only (is-oracle-fresh)
  (< (- burn-block-height (var-get oracle-timestamp)) MAX_ORACLE_AGE)
)

(define-read-only (get-stability-pool)
  (var-get stability-pool)
)

(define-read-only (get-governance-parameters)
  {
    min-collateral-ratio: (var-get governance-min-collateral-ratio),
    liquidation-threshold: (var-get governance-liquidation-threshold),
    stability-fee: (var-get governance-stability-fee)
  }
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? governance-proposals proposal-id)
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? governance-votes {proposal-id: proposal-id, voter: voter})
)

(define-read-only (get-voting-power (user principal))
  (ft-get-balance stable-token user)
)

(define-read-only (get-flash-loan-info)
  {
    fee-bps: FLASH_LOAN_FEE_BPS,
    max-amount: MAX_FLASH_LOAN_AMOUNT,
    total-fees-collected: (var-get total-flash-loan-fees),
    active: (var-get flash-loan-active)
  }
)

(define-read-only (calculate-flash-loan-fee (amount uint))
  (/ (* amount FLASH_LOAN_FEE_BPS) u10000)
)

(define-read-only (get-user-rewards (user principal))
  (default-to
    {accumulated-rewards: u0, last-claim-block: u0, last-reward-block: u0}
    (map-get? user-rewards user)
  )
)

(define-read-only (is-eligible-for-rewards (user principal))
  (let ((position (get-user-position user)))
    (and
      (> (get collateral position) u0)
      (> (get debt position) u0)
      (>= (get-collateral-ratio user) REWARD_THRESHOLD_RATIO)
    )
  )
)

(define-read-only (calculate-user-reward (user principal))
  (if (is-eligible-for-rewards user)
    (let (
      (position (get-user-position user))
      (debt-amount (get debt position))
      (reward-amount (/ (* debt-amount REWARD_RATE_BPS) u10000))
    )
      reward-amount
    )
    u0
  )
)

(define-read-only (get-reward-pool-info)
  {
    total-pool: (var-get reward-pool),
    total-distributed: (var-get total-rewards-distributed),
    last-distribution-block: (var-get last-reward-distribution),
    reward-rate-bps: REWARD_RATE_BPS,
    reward-threshold-ratio: REWARD_THRESHOLD_RATIO
  }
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
    (fee-amount (/ (* (get debt position) (var-get governance-stability-fee) blocks-passed) (* u365 u144 u100)))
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
        (>= (/ (* new-collateral (var-get oracle-price)) (* current-debt u100)) (var-get governance-min-collateral-ratio))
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

(define-public (create-governance-proposal (parameter-type (string-ascii 32)) (new-value uint))
  (let ((current-balance (ft-get-balance stable-token tx-sender)))
    (asserts! (>= current-balance MIN_PROPOSAL_THRESHOLD) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> new-value u0) ERR_INVALID_AMOUNT)
    (let ((proposal-id (+ (var-get proposal-nonce) u1)))
      (map-set governance-proposals proposal-id
        {
          proposer: tx-sender,
          parameter-type: parameter-type,
          new-value: new-value,
          votes-for: u0,
          votes-against: u0,
          start-block: burn-block-height,
          executed: false
        }
      )
      (var-set proposal-nonce proposal-id)
      (ok proposal-id)
    )
  )
)

(define-public (vote-on-proposal (proposal-id uint) (support bool))
  (let (
    (proposal (unwrap! (map-get? governance-proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    (voting-power (ft-get-balance stable-token tx-sender))
    (vote-key {proposal-id: proposal-id, voter: tx-sender})
  )
    (asserts! (> voting-power u0) ERR_INSUFFICIENT_BALANCE)
    (asserts! (< burn-block-height (+ (get start-block proposal) VOTING_PERIOD)) ERR_VOTING_PERIOD_ENDED)
    (asserts! (is-none (map-get? governance-votes vote-key)) ERR_ALREADY_VOTED)
    
    (map-set governance-votes vote-key {vote: support, voting-power: voting-power})
    
    (if support
      (map-set governance-proposals proposal-id
        (merge proposal {votes-for: (+ (get votes-for proposal) voting-power)})
      )
      (map-set governance-proposals proposal-id
        (merge proposal {votes-against: (+ (get votes-against proposal) voting-power)})
      )
    )
    (ok support)
  )
)

(define-public (execute-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? governance-proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
  )
    (asserts! (>= burn-block-height (+ (get start-block proposal) VOTING_PERIOD)) ERR_VOTING_PERIOD_ENDED)
    (asserts! (not (get executed proposal)) ERR_PROPOSAL_NOT_EXECUTABLE)
    (asserts! (> (get votes-for proposal) (get votes-against proposal)) ERR_PROPOSAL_NOT_EXECUTABLE)
    
    (if (is-eq (get parameter-type proposal) "min-collateral-ratio")
      (var-set governance-min-collateral-ratio (get new-value proposal))
      (if (is-eq (get parameter-type proposal) "liquidation-threshold")
        (var-set governance-liquidation-threshold (get new-value proposal))
        (if (is-eq (get parameter-type proposal) "stability-fee")
          (var-set governance-stability-fee (get new-value proposal))
          false
        )
      )
    )
    
    (map-set governance-proposals proposal-id
      (merge proposal {executed: true})
    )
    (ok (get new-value proposal))
  )
)

(define-public (flash-loan (amount uint))
  (let (
    (fee (calculate-flash-loan-fee amount))
    (total-repayment (+ amount fee))
    (initial-balance (ft-get-balance stable-token tx-sender))
  )
    (asserts! (not (var-get emergency-pause)) ERR_UNAUTHORIZED)
    (asserts! (not (var-get flash-loan-active)) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (<= amount MAX_FLASH_LOAN_AMOUNT) ERR_INVALID_AMOUNT)
    
    (var-set flash-loan-active true)
    (try! (ft-mint? stable-token amount tx-sender))
    (ok {amount: amount, fee: fee, repayment-required: total-repayment})
  )
)

(define-public (repay-flash-loan (amount uint))
  (let (
    (fee (calculate-flash-loan-fee amount))
    (total-repayment (+ amount fee))
  )
    (asserts! (var-get flash-loan-active) ERR_UNAUTHORIZED)
    (asserts! (>= (ft-get-balance stable-token tx-sender) total-repayment) ERR_FLASH_LOAN_NOT_REPAID)
    
    (try! (ft-burn? stable-token total-repayment tx-sender))
    (var-set total-flash-loan-fees (+ (var-get total-flash-loan-fees) fee))
    (var-set flash-loan-active false)
    (ok total-repayment)
  )
)

(define-public (withdraw-flash-loan-fees (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (<= amount (var-get total-flash-loan-fees)) ERR_INSUFFICIENT_BALANCE)

    (try! (ft-mint? stable-token amount tx-sender))
    (var-set total-flash-loan-fees (- (var-get total-flash-loan-fees) amount))
    (ok amount)
  )
)

(define-public (fund-reward-pool (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set reward-pool (+ (var-get reward-pool) amount))
    (ok amount)
  )
)

(define-public (claim-rewards)
  (let (
    (user-reward-data (get-user-rewards tx-sender))
    (eligible (is-eligible-for-rewards tx-sender))
    (reward-amount (calculate-user-reward tx-sender))
    (available-pool (var-get reward-pool))
  )
    (asserts! eligible ERR_INSUFFICIENT_COLLATERAL)
    (asserts! (> reward-amount u0) ERR_NO_REWARDS_AVAILABLE)
    (asserts! (<= reward-amount available-pool) ERR_NO_REWARDS_AVAILABLE)

    (let ((current-block burn-block-height))
      (asserts! (or
        (is-eq (get last-claim-block user-reward-data) u0)
        (>= (- current-block (get last-claim-block user-reward-data)) REWARD_DISTRIBUTION_INTERVAL)
      ) ERR_REWARD_ALREADY_CLAIMED)

      (try! (as-contract (stx-transfer? reward-amount tx-sender tx-sender)))
      (map-set user-rewards tx-sender
        {
          accumulated-rewards: (+ (get accumulated-rewards user-reward-data) reward-amount),
          last-claim-block: current-block,
          last-reward-block: current-block
        }
      )
      (var-set reward-pool (- available-pool reward-amount))
      (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) reward-amount))
      (ok reward-amount)
    )
  )
)

(define-public (distribute-rewards (users (list 10 principal)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (fold distribute-reward-to-user users u0)
    (ok (len users))
  )
)

(define-private (distribute-reward-to-user (user principal) (count uint))
  (if (is-eligible-for-rewards user)
    (let (
      (reward-amount (calculate-user-reward user))
      (available-pool (var-get reward-pool))
      (user-reward-data (get-user-rewards user))
    )
      (if (and (> reward-amount u0) (<= reward-amount available-pool))
        (begin
          (map-set user-rewards user
            {
              accumulated-rewards: (+ (get accumulated-rewards user-reward-data) reward-amount),
              last-claim-block: burn-block-height,
              last-reward-block: burn-block-height
            }
          )
          (var-set reward-pool (- available-pool reward-amount))
          (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) reward-amount))
          (+ count u1)
        )
        count
      )
    )
    count
  )
)

(define-public (propose-position-transfer (to principal))
  (let (
    (sender tx-sender)
    (key {from: sender, to: to})
    (sender-position (get-user-position sender))
    (recipient-position (get-user-position to))
    (sender-total (+ (get collateral sender-position) (get debt sender-position)))
    (recipient-total (+ (get collateral recipient-position) (get debt recipient-position)))
  )
    (asserts! (not (var-get emergency-pause)) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq sender to)) ERR_TRANSFER_NOT_ALLOWED)
    (asserts! (> sender-total u0) ERR_POSITION_EMPTY)
    (asserts! (is-eq recipient-total u0) ERR_RECIPIENT_NOT_EMPTY)
    (asserts! (is-none (map-get? position-transfer-requests key)) ERR_TRANSFER_NOT_ALLOWED)
    (ok (map-set position-transfer-requests key true))
  )
)

(define-public (accept-position-transfer (from principal))
  (let (
    (sender from)
    (recipient tx-sender)
    (key {from: sender, to: recipient})
    (has-request (default-to false (map-get? position-transfer-requests key)))
    (from-position (get-user-position sender))
    (recipient-position (get-user-position recipient))
    (recipient-total (+ (get collateral recipient-position) (get debt recipient-position)))
  )
    (asserts! (not (var-get emergency-pause)) ERR_UNAUTHORIZED)
    (asserts! has-request ERR_TRANSFER_NOT_FOUND)
    (asserts! (is-eq recipient-total u0) ERR_RECIPIENT_NOT_EMPTY)
    (map-set user-positions recipient
      {
        collateral: (get collateral from-position),
        debt: (get debt from-position),
        last-update: (get last-update from-position)
      }
    )
    (map-set user-positions sender
      {
        collateral: u0,
        debt: u0,
        last-update: burn-block-height
      }
    )
    (map-delete position-transfer-requests key)
    (ok true)
  )
)

(define-read-only (get-name)
  (ok TOKEN_NAME)
)

(define-read-only (get-symbol)
  (ok TOKEN_SYMBOL)
)

(define-read-only (get-decimals)
  (ok TOKEN_DECIMALS)
)

(define-read-only (get-token-uri)
  (ok none)
)

(define-read-only (get-balance (account principal))
  (ok (ft-get-balance stable-token account))
)

(define-read-only (get-total-supply)
  (ok (ft-get-supply stable-token))
)

(define-public (transfer (amount uint) (sender principal) (recipient principal) (memo (optional (buff 34))))
  (begin
    (asserts! (is-eq tx-sender sender) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (ft-transfer? stable-token amount sender recipient))
    (ok true)
  )
)

