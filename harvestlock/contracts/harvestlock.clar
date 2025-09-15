;; Parametric Crop Insurance
;; Automatic payouts based on predefined weather triggers without requiring claims

;; Insurance policies
(define-map coverage-contracts
  { contract-id: uint }
  {
    holder: principal,
    region-code: (string-ascii 64),          ;; Geographic identifier
    plant-variety: (string-ascii 32),        ;; Type of crop insured
    max-payout: uint,                        ;; Maximum payout amount
    fee-paid: uint,                          ;; Premium paid
    coverage-start: uint,                    ;; Block height when coverage begins
    coverage-end: uint,                      ;; Block height when coverage ends
    is-active: bool,                         ;; Whether policy is currently active
    dry-limit: int,                          ;; Rainfall threshold in mm below which payout triggers
    flood-limit: int,                        ;; Rainfall threshold in mm above which payout triggers
    cold-limit: int,                         ;; Temperature threshold in Celsius below which payout triggers
    claim-processed: bool,                   ;; Whether a payout has been executed
    data-source: principal                   ;; Weather data oracle
  }
)

;; Weather data records
(define-map climate-records
  { region-code: (string-ascii 64), recorded-at: uint }
  {
    precipitation-mm: int,       ;; Rainfall in millimeters
    temp-celsius: int,           ;; Temperature in Celsius
    moisture-percent: uint,      ;; Humidity percentage
    reporter: principal,         ;; Oracle that recorded data
    is-verified: bool            ;; Whether data is verified by multiple oracles
  }
)

;; Authorized weather oracles
(define-map approved-sources
  { data-provider: principal }
  {
    provider-name: (string-utf8 128),
    approval-date: uint,
    approved-by: principal,
    is-active: bool
  }
)

;; Risk pools for each crop type
(define-map insurance-funds
  { plant-variety: (string-ascii 32) }
  {
    collected-fees: uint,        ;; Total premiums collected for this crop
    paid-claims: uint,           ;; Total payouts made
    live-contracts: uint,        ;; Number of active policies
    target-ratio: uint,          ;; Target reserve ratio (out of 10000)
    fund-balance: uint           ;; Current STX balance in the pool
  }
)

;; Next available policy ID
(define-data-var next-contract-id uint u0)

;; Protocol fees
(define-data-var system-fee-rate uint u500)  ;; 5% of premiums
(define-data-var fee-collector principal tx-sender)

;; Register an oracle provider
(define-public (register-data-source (provider-name (string-utf8 128)))
  (begin
    ;; In a real implementation, this would require governance approval
    ;; Simplified for this example
    
    (map-set approved-sources
      { data-provider: tx-sender }
      {
        provider-name: provider-name,
        approval-date: block-height,
        approved-by: tx-sender,
        is-active: true
      }
    )
    
    (ok true)
  )
)

;; Check if sender is an authorized oracle
(define-private (is-approved-source (data-provider principal))
  (default-to 
    false 
    (get is-active (map-get? approved-sources { data-provider: data-provider }))
  )
)

;; Create a new insurance policy
(define-public (create-coverage
                (region-code (string-ascii 64))
                (plant-variety (string-ascii 32))
                (max-payout uint)
                (fee-paid uint)
                (protection-period uint)
                (dry-limit int)
                (flood-limit int)
                (cold-limit int)
                (data-source principal))
  (let
    ((contract-id (var-get next-contract-id))
     (start-block block-height)
     (end-block (+ block-height protection-period))
     (system-fee (/ (* fee-paid (var-get system-fee-rate)) u10000))
     (pool-contribution (- fee-paid system-fee)))
    
    ;; Validate parameters
    (asserts! (> max-payout u0) (err u"Coverage amount must be positive"))
    (asserts! (> fee-paid u0) (err u"Premium amount must be positive"))
    (asserts! (>= protection-period u1000) (err u"Coverage duration too short"))
    (asserts! (> dry-limit (to-int u0)) (err u"Invalid drought threshold"))
    (asserts! (> flood-limit dry-limit) (err u"Invalid excess rain threshold"))
    (asserts! (< cold-limit (to-int u30)) (err u"Invalid frost threshold"))
    (asserts! (is-approved-source data-source) (err u"Oracle provider not authorized"))
    
    ;; Transfer premium payment
    (asserts! (is-ok (stx-transfer? fee-paid tx-sender (as-contract tx-sender))) 
             (err u"Failed to transfer premium payment"))
    
    ;; Transfer protocol fee
    (asserts! (is-ok (as-contract (stx-transfer? system-fee tx-sender (var-get fee-collector))))
             (err u"Failed to transfer protocol fee"))
    
    ;; Create the policy
    (map-set coverage-contracts
      { contract-id: contract-id }
      {
        holder: tx-sender,
        region-code: region-code,
        plant-variety: plant-variety,
        max-payout: max-payout,
        fee-paid: fee-paid,
        coverage-start: start-block,
        coverage-end: end-block,
        is-active: true,
        dry-limit: dry-limit,
        flood-limit: flood-limit,
        cold-limit: cold-limit,
        claim-processed: false,
        data-source: data-source
      }
    )
    
    ;; Set next policy ID now to avoid any race conditions
    (var-set next-contract-id (+ contract-id u1))
    
    ;; Update risk pool
    (match (map-get? insurance-funds { plant-variety: plant-variety })
      existing-fund (map-set insurance-funds
                      { plant-variety: plant-variety }
                      {
                        collected-fees: (+ (get collected-fees existing-fund) pool-contribution),
                        paid-claims: (get paid-claims existing-fund),
                        live-contracts: (+ (get live-contracts existing-fund) u1),
                        target-ratio: (get target-ratio existing-fund),
                        fund-balance: (+ (get fund-balance existing-fund) pool-contribution)
                      }
                    )
      ;; Create new pool if it doesn't exist
      (map-set insurance-funds
        { plant-variety: plant-variety }
        {
          collected-fees: pool-contribution,
          paid-claims: u0,
          live-contracts: u1,
          target-ratio: u7000,  ;; Default 70% reserve ratio
          fund-balance: pool-contribution
        }
      )
    )
    
    ;; Policy ID counter increment was moved above to avoid race conditions
    
    (ok contract-id)
  )
)

;; Submit weather data (oracle only)
(define-public (submit-climate-data
                (region-code (string-ascii 64))
                (precipitation-mm int)
                (temp-celsius int)
                (moisture-percent uint))
  (begin
    ;; Validate oracle authorization
    (asserts! (is-approved-source tx-sender) (err u"Not authorized as oracle"))
    
    ;; Record weather data
    (map-set climate-records
      { region-code: region-code, recorded-at: block-height }
      {
        precipitation-mm: precipitation-mm,
        temp-celsius: temp-celsius,
        moisture-percent: moisture-percent,
        reporter: tx-sender,
        is-verified: false  ;; Would need verification from multiple oracles in production
      }
    )
    
    ;; Process any policies that might be triggered by this data
    (try! (process-climate-triggers region-code))
    
    (ok true)
  )
)

;; Process weather triggers for policies
(define-private (process-climate-triggers (region-code (string-ascii 64)))
  (begin
    ;; In a real implementation, this would iterate through all policies for the location
    ;; and check trigger conditions. Simplified for this example.
    
    ;; Return early if no policies match, to avoid any future issues
    
    ;; For demonstration, we'll process a dummy policy ID 0
    (let ((contract-opt (map-get? coverage-contracts { contract-id: u0 })))
      (if (is-some contract-opt)
        (let ((coverage (unwrap-panic contract-opt)))
          (if (and (is-eq (get region-code coverage) region-code)
                 (get is-active coverage)
                 (not (get claim-processed coverage))
                 (<= (get coverage-start coverage) block-height)
                 (>= (get coverage-end coverage) block-height))
            ;; Policy matches criteria, check triggers
            (let ((trigger-result (check-coverage-triggers u0 coverage)))
              (if (is-ok trigger-result)
                (ok true)
                trigger-result))
            ;; Policy doesn't match criteria
            (ok true)))
        ;; No policy found
        (ok true)))
  )
)

;; Check if policy triggers are met
(define-private (check-coverage-triggers (contract-id uint) (coverage (tuple 
                                         (holder principal)
                                         (region-code (string-ascii 64))
                                         (plant-variety (string-ascii 32))
                                         (max-payout uint)
                                         (fee-paid uint)
                                         (coverage-start uint)
                                         (coverage-end uint)
                                         (is-active bool)
                                         (dry-limit int)
                                         (flood-limit int)
                                         (cold-limit int)
                                         (claim-processed bool)
                                         (data-source principal))))
  (let
    ((climate-data (unwrap! (map-get? climate-records 
                       { region-code: (get region-code coverage), recorded-at: block-height })
                      (err u"Weather data not found"))))
    
    ;; Check if any trigger conditions are met
    (if (or (< (get precipitation-mm climate-data) (get dry-limit coverage))
            (> (get precipitation-mm climate-data) (get flood-limit coverage))
            (< (get temp-celsius climate-data) (get cold-limit coverage)))
        ;; Trigger conditions met, execute payout
        (execute-coverage-payout contract-id)
        (ok false)
    )
  )
)

;; Execute policy payout
(define-private (execute-coverage-payout (contract-id uint))
  (let
    ((contract-opt (map-get? coverage-contracts { contract-id: contract-id })))
    
    ;; Check if policy exists
    (asserts! (is-some contract-opt) (err u"Policy not found"))
    (let ((coverage (unwrap-panic contract-opt)))
      
      ;; Validate policy is active and payout not already executed
      (asserts! (get is-active coverage) (err u"Policy not active"))
      (asserts! (not (get claim-processed coverage)) (err u"Payout already executed"))
      
      ;; Update policy status
      (map-set coverage-contracts
        { contract-id: contract-id }
        (merge coverage { claim-processed: true, is-active: false })
      )
      
      ;; Update risk pool
      (let ((insurance-fund (map-get? insurance-funds { plant-variety: (get plant-variety coverage) })))
        (asserts! (is-some insurance-fund) (err u"Risk pool not found"))
        
        (let ((fund (unwrap-panic insurance-fund)))
          (map-set insurance-funds
            { plant-variety: (get plant-variety coverage) }
            {
              collected-fees: (get collected-fees fund),
              paid-claims: (+ (get paid-claims fund) (get max-payout coverage)),
              live-contracts: (- (get live-contracts fund) u1),
              target-ratio: (get target-ratio fund),
              fund-balance: (- (get fund-balance fund) (get max-payout coverage))
            }
          )
        )
      )
      
      ;; Transfer payout to policyholder
      (asserts! (is-ok (as-contract (stx-transfer? (get max-payout coverage) tx-sender (get holder coverage))))
                (err u"Failed to transfer payout"))
      
      (ok true)
    )
  )
)

;; Allow a user to cancel policy before end date (partial refund)
(define-public (cancel-coverage (contract-id uint))
  (let
    ((contract-opt (map-get? coverage-contracts { contract-id: contract-id })))
    
    ;; Validate policy exists
    (asserts! (is-some contract-opt) (err u"Policy not found"))
    (let ((coverage (unwrap-panic contract-opt)))
      
      ;; Validate
      (asserts! (is-eq tx-sender (get holder coverage)) (err u"Not the policyholder"))
      (asserts! (get is-active coverage) (err u"Policy not active"))
      (asserts! (not (get claim-processed coverage)) (err u"Payout already executed"))
      
      ;; Calculate refund based on time remaining
      (let
        ((total-duration (- (get coverage-end coverage) (get coverage-start coverage)))
         (elapsed-duration (- block-height (get coverage-start coverage)))
         (remaining-duration (- total-duration elapsed-duration))
         (refund-percentage (/ (* remaining-duration u10000) total-duration))
         (refund-amount (/ (* (get fee-paid coverage) refund-percentage) u10000)))
        
        ;; Update policy status
        (map-set coverage-contracts
          { contract-id: contract-id }
          (merge coverage { is-active: false })
        )
        
        ;; Update risk pool
        (let ((insurance-fund (map-get? insurance-funds { plant-variety: (get plant-variety coverage) })))
          (asserts! (is-some insurance-fund) (err u"Risk pool not found"))
          
          (let ((fund (unwrap-panic insurance-fund)))
            (map-set insurance-funds
              { plant-variety: (get plant-variety coverage) }
              {
                collected-fees: (get collected-fees fund),
                paid-claims: (get paid-claims fund),
                live-contracts: (- (get live-contracts fund) u1),
                target-ratio: (get target-ratio fund),
                fund-balance: (- (get fund-balance fund) refund-amount)
              }
            )
          )
        )
        
        ;; Transfer refund to policyholder
        (asserts! (is-ok (as-contract (stx-transfer? refund-amount tx-sender (get holder coverage))))
                  (err u"Failed to transfer refund"))
        
        (ok refund-amount)
      )
    )
  )
)

;; Verify weather data (multiple oracles required)
(define-public (verify-climate-data
                (region-code (string-ascii 64))
                (recorded-at uint)
                (precipitation-mm int)
                (temp-celsius int)
                (moisture-percent uint))
  (let
    ((climate-record (unwrap! (map-get? climate-records 
                              { region-code: region-code, recorded-at: recorded-at })
                             (err u"Weather data not found"))))
    
    ;; Validate oracle authorization
    (asserts! (is-approved-source tx-sender) (err u"Not authorized as oracle"))
    (asserts! (not (is-eq tx-sender (get reporter climate-record))) 
              (err u"Cannot verify own data"))
    
    ;; Check if data matches within acceptable margin of error
    (asserts! (< (abs (- precipitation-mm (get precipitation-mm climate-record))) (to-int u5)) 
              (err u"Rainfall data differs too much"))
    (asserts! (< (abs (- temp-celsius (get temp-celsius climate-record))) (to-int u2)) 
              (err u"Temperature data differs too much"))
    (asserts! (< (abs-uint moisture-percent (get moisture-percent climate-record)) u5) 
              (err u"Humidity data differs too much"))
    
    ;; Mark data as verified
    (map-set climate-records
      { region-code: region-code, recorded-at: recorded-at }
      (merge climate-record { is-verified: true })
    )
    
    (ok true)
  )
)

;; Manually trigger policy evaluation (for testing or backup)
(define-public (evaluate-coverage (contract-id uint))
  (let
    ((coverage (unwrap! (map-get? coverage-contracts { contract-id: contract-id }) 
                     (err u"Policy not found")))
     (latest-climate (get-latest-climate (get region-code coverage))))
    
    ;; Validate
    (asserts! (or (is-eq tx-sender (get holder coverage))
                 (is-eq tx-sender (get data-source coverage)))
              (err u"Not authorized"))
    (asserts! (get is-active coverage) (err u"Policy not active"))
    (asserts! (not (get claim-processed coverage)) (err u"Payout already executed"))
    (asserts! (is-some latest-climate) (err u"No weather data available"))
    
    ;; Check if any trigger conditions are met
    (let ((climate-data (unwrap-panic latest-climate)))
      (if (or (< (get precipitation-mm climate-data) (get dry-limit coverage))
              (> (get precipitation-mm climate-data) (get flood-limit coverage))
              (< (get temp-celsius climate-data) (get cold-limit coverage)))
          ;; Trigger conditions met, execute payout
          (execute-coverage-payout contract-id)
          (ok false)
      )
    )
  )
)

;; Get latest weather data for a location
(define-private (get-latest-climate (region-code (string-ascii 64)))
  ;; In a real implementation, this would search for the most recent data
  ;; Simplified for this example
  (map-get? climate-records { region-code: region-code, recorded-at: block-height })
)

;; Utility function for absolute value (int)
(define-private (abs (x int))
  (if (< x (to-int u0)) (to-int (- u0 (to-uint x))) x)
)

;; Utility function for absolute value (uint)
(define-private (abs-uint (x uint) (y uint))
  (if (> x y) (- x y) (- y x))
)

;; Read-only functions

;; Get policy details
(define-read-only (get-coverage (contract-id uint))
  (ok (unwrap! (map-get? coverage-contracts { contract-id: contract-id }) (err u"Policy not found")))
)

;; Get weather data
(define-read-only (get-climate-data (region-code (string-ascii 64)) (recorded-at uint))
  (ok (unwrap! (map-get? climate-records { region-code: region-code, recorded-at: recorded-at })
              (err u"Weather data not found")))
)

;; Get risk pool information
(define-read-only (get-insurance-fund (plant-variety (string-ascii 32)))
  (ok (unwrap! (map-get? insurance-funds { plant-variety: plant-variety }) (err u"Risk pool not found")))
)

;; Check if oracle is authorized
(define-read-only (check-source-approval (data-provider principal))
  (ok (is-approved-source data-provider))
)