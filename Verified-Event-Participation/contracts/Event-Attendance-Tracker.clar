;; Verifiable Event Attendance & Rewards Protocol Smart Contract
;; 
;; This smart contract provides a decentralized system for tracking event attendance
;; and distributing cryptocurrency rewards based on verified participation. Event
;; organizers can create events with configurable reward structures, participants
;; check in/out to record attendance, authorized verifiers validate participation,
;; and rewards are automatically distributed to verified attendees who meet the
;; minimum engagement requirements.

;; Authorization and access control errors
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-VERIFIER-ALREADY-AUTHORIZED (err u1003))
(define-constant ERR-VERIFIER-NOT-AUTHORIZED (err u1004))
(define-constant ERR-INVALID-PRINCIPAL-ADDRESS (err u1002))

;; Reward and claim related errors
(define-constant ERR-REWARD-ALREADY-CLAIMED (err u101))
(define-constant ERR-NO-REWARD-AVAILABLE (err u104))
(define-constant ERR-INSUFFICIENT-TREASURY-BALANCE (err u106))

;; Event status and lifecycle errors
(define-constant ERR-EVENT-NOT-FINISHED (err u102))
(define-constant ERR-EVENT-EXPIRED (err u103))
(define-constant ERR-EVENT-NOT-FOUND (err u105))
(define-constant ERR-DUPLICATE-EVENT-REGISTRATION (err u108))
(define-constant ERR-EVENT-CURRENTLY-INACTIVE (err u120))
(define-constant ERR-EVENT-ALREADY-DEACTIVATED (err u1006))

;; Event configuration validation errors
(define-constant ERR-INVALID-DURATION-RANGE (err u107))
(define-constant ERR-INVALID-START-TIME (err u110))
(define-constant ERR-INVALID-REWARD-CONFIGURATION (err u111))
(define-constant ERR-INVALID-MINIMUM-PARTICIPATION (err u112))
(define-constant ERR-INVALID-EVENT-TITLE (err u2000))
(define-constant ERR-INVALID-EVENT-DESCRIPTION (err u2001))
(define-constant ERR-INVALID-TEXT-FORMAT (err u2002))

;; Attendance verification errors
(define-constant ERR-MISSING-CHECK-IN-RECORD (err u121))
(define-constant ERR-ATTENDANCE-ALREADY-VERIFIED (err u122))
(define-constant ERR-INVALID-PARTICIPANT-ADDRESS (err u123))

;; Treasury operation errors
(define-constant ERR-INVALID-DEPOSIT-AMOUNT (err u1005))
(define-constant ERR-TRANSFER-OPERATION-FAILED (err u1007))

;; Event duration constraints (in blocks, approximately 10 minutes per block)
(define-constant max-event-duration-blocks u52560) ;; ~365 days
(define-constant min-event-duration-blocks u144)   ;; ~1 day

;; Reward amount limits (in microSTX)
(define-constant max-reward-per-participant u1000000000000)

;; Text content length constraints
(define-constant min-title-length u3)
(define-constant max-title-length u50)
(define-constant min-description-length u10)
(define-constant max-description-length u200)

;; Standard burn address for validation checks
(define-constant burn-address 'SP000000000000000000002Q6VF78)

;; Contract administrator with full privileges
(define-data-var contract-admin principal tx-sender)

;; Sequential counter for generating unique event identifiers
(define-data-var next-event-id uint u0)

;; Total STX held in contract for reward distribution
(define-data-var treasury-stx-balance uint u0)

;; Stores complete event configuration and metadata
(define-map events
    uint 
    {
        title: (string-ascii 50),
        description: (string-ascii 200),
        start-block: uint,
        end-block: uint,
        base-reward: uint,
        bonus-reward: uint,
        min-attendance-blocks: uint,
        organizer: principal,
        active: bool
    })

;; Tracks participant attendance records for each event
(define-map attendance-records
    { event-id: uint, participant: principal }
    {
        check-in-block: uint,
        check-out-block: uint,
        attendance-duration: uint,
        verified: bool
    })

;; Records verification metadata for auditing purposes
(define-map verification-metadata
    { event-id: uint, participant: principal }
    {
        verifier: principal,
        verified-at-block: uint
    })

;; Tracks reward claims to prevent double-claiming
(define-map claimed-rewards
    { event-id: uint, participant: principal }
    {
        amount-claimed: uint,
        claimed-at-block: uint,
        reward-tier: uint ;; 1 = base only, 2 = base + bonus
    })

;; Maintains list of principals authorized to verify attendance
(define-map authorized-verifiers principal bool)

;; Returns the current contract administrator
(define-read-only (get-admin)
    (var-get contract-admin))

;; Retrieves full event details by ID
(define-read-only (get-event-details (event-id uint))
    (map-get? events event-id))

;; Retrieves attendance record for a specific participant and event
(define-read-only (get-attendance-record (event-id uint) (participant principal))
    (map-get? attendance-records {event-id: event-id, participant: participant}))

;; Retrieves reward claim details for a participant
(define-read-only (get-claim-details (event-id uint) (participant principal))
    (map-get? claimed-rewards {event-id: event-id, participant: participant}))

;; Checks if a principal is authorized to verify attendance
(define-read-only (is-authorized-verifier (verifier principal))
    (default-to false (map-get? authorized-verifiers verifier)))

;; Checks if an event exists in the system
(define-read-only (does-event-exist (event-id uint))
    (is-some (map-get? events event-id)))

;; Determines if a participant's attendance is eligible for verification
(define-read-only (can-verify-attendance (event-id uint) (participant principal))
    (let ((attendance (get-attendance-record event-id participant))
          (event-info (get-event-details event-id)))
        (and 
            (is-some attendance)
            (is-some event-info)
            (get active (unwrap! event-info false))
            (> (get check-in-block (unwrap! attendance false)) u0)
            (not (get verified (unwrap! attendance false)))
        )))

;; Retrieves verification metadata for an attendance record
(define-read-only (get-verification-info (event-id uint) (participant principal))
    (map-get? verification-metadata {event-id: event-id, participant: participant}))

;; Returns comprehensive verification status including metadata
(define-read-only (get-full-verification-status (event-id uint) (participant principal))
    (let ((attendance (get-attendance-record event-id participant))
          (verification-info (get-verification-info event-id participant)))
        {
            is-verified: (match attendance
                        record (get verified record)
                        false),
            verification-metadata: verification-info
        }))

;; Validates text content doesn't start or end with whitespace
(define-private (is-valid-text (text (string-ascii 200)))
    (let ((text-length (len text)))
        (and
            (> text-length u0)
            (not (is-eq (unwrap-panic (element-at text u0)) " "))
            (not (is-eq (unwrap-panic (element-at text (- text-length u1))) " ")))))

;; Creates a new event with reward configuration
;; Only callable by contract administrator
;; Returns the new event ID if successful
(define-public (create-event 
    (title (string-ascii 50)) 
    (description (string-ascii 200))
    (start-block uint)
    (duration-blocks uint)
    (base-reward uint)
    (bonus-reward uint)
    (min-participation-blocks uint))
    (let ((new-event-id (+ (var-get next-event-id) u1))
          (end-block (+ start-block duration-blocks))
          (current-block block-height)
          (title-len (len title))
          (desc-len (len description)))
        (begin
            ;; Only admin can create events
            (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED-ACCESS)

            ;; Validate title length and format
            (asserts! (and (>= title-len min-title-length)
                          (<= title-len max-title-length)
                          (is-valid-text title))
                     ERR-INVALID-EVENT-TITLE)

            ;; Validate description length and format
            (asserts! (and (>= desc-len min-description-length)
                          (<= desc-len max-description-length)
                          (is-valid-text description))
                     ERR-INVALID-EVENT-DESCRIPTION)

            ;; Validate event duration is within acceptable range
            (asserts! (and (>= duration-blocks min-event-duration-blocks) 
                          (<= duration-blocks max-event-duration-blocks)) 
                     ERR-INVALID-DURATION-RANGE)

            ;; Event must start in the future
            (asserts! (> start-block current-block) 
                     ERR-INVALID-START-TIME)

            ;; Validate reward amounts
            (asserts! (and (<= base-reward max-reward-per-participant)
                          (<= bonus-reward max-reward-per-participant)
                          (> base-reward u0))
                     ERR-INVALID-REWARD-CONFIGURATION)

            ;; Minimum participation must be reasonable
            (asserts! (and (> min-participation-blocks u0)
                          (<= min-participation-blocks duration-blocks))
                     ERR-INVALID-MINIMUM-PARTICIPATION)

            ;; Store event configuration
            (map-set events new-event-id
                {
                    title: title,
                    description: description,
                    start-block: start-block,
                    end-block: end-block,
                    base-reward: base-reward,
                    bonus-reward: bonus-reward,
                    min-attendance-blocks: min-participation-blocks,
                    organizer: tx-sender,
                    active: true
                })

            ;; Increment counter for next event
            (var-set next-event-id new-event-id)
            (ok new-event-id))))

;; Deactivates an event, preventing new check-ins and verifications
;; Only callable by contract administrator
(define-public (deactivate-event (event-id uint))
    (let ((event-info (unwrap! (get-event-details event-id) ERR-EVENT-NOT-FOUND)))
        (begin
            ;; Only admin can deactivate events
            (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED-ACCESS)
            
            ;; Event must currently be active
            (asserts! (get active event-info) ERR-EVENT-ALREADY-DEACTIVATED)
            
            ;; Update event status to inactive
            (map-set events event-id
                (merge event-info {active: false}))
            (ok true))))

;; Records participant check-in at event start
;; Can only check in once per event during the event window
(define-public (check-in (event-id uint))
    (let ((event-info (unwrap! (get-event-details event-id) ERR-EVENT-NOT-FOUND)))
        (begin
            ;; Event must be active
            (asserts! (get active event-info) ERR-EVENT-EXPIRED)
            
            ;; Event must have started
            (asserts! (>= block-height (get start-block event-info)) ERR-EVENT-NOT-FINISHED)
            
            ;; Event must not have ended
            (asserts! (< block-height (get end-block event-info)) ERR-EVENT-EXPIRED)
            
            ;; No existing attendance record for this participant
            (asserts! (is-none (get-attendance-record event-id tx-sender)) ERR-DUPLICATE-EVENT-REGISTRATION)
            
            ;; Create attendance record with check-in time
            (map-set attendance-records
                {event-id: event-id, participant: tx-sender}
                {
                    check-in-block: block-height,
                    check-out-block: u0,
                    attendance-duration: u0,
                    verified: false
                })
            (ok true))))

;; Records participant check-out and calculates total attendance duration
;; Returns the number of blocks attended
(define-public (check-out (event-id uint))
    (let ((attendance (unwrap! (get-attendance-record event-id tx-sender) ERR-EVENT-NOT-FOUND))
          (event-info (unwrap! (get-event-details event-id) ERR-EVENT-NOT-FOUND)))
        (begin
            ;; Event must still be active
            (asserts! (get active event-info) ERR-EVENT-EXPIRED)
            
            ;; Check-out must be after check-in
            (asserts! (> block-height (get check-in-block attendance)) ERR-INVALID-DURATION-RANGE)
            
            ;; Calculate attendance duration
            (let ((duration (- block-height (get check-in-block attendance))))
                ;; Update attendance record with check-out time and duration
                (map-set attendance-records
                    {event-id: event-id, participant: tx-sender}
                    {
                        check-in-block: (get check-in-block attendance),
                        check-out-block: block-height,
                        attendance-duration: duration,
                        verified: false
                    })
                (ok duration)))))

;; Verifies a participant's attendance for an event
;; Only callable by authorized verifiers
;; Cannot verify own attendance
(define-public (verify-attendance (event-id uint) (participant principal))
    (let ((attendance (unwrap! (get-attendance-record event-id participant) ERR-EVENT-NOT-FOUND))
          (event-info (unwrap! (get-event-details event-id) ERR-EVENT-NOT-FOUND)))
        (begin
            ;; Caller must be authorized verifier
            (asserts! (is-authorized-verifier tx-sender) ERR-UNAUTHORIZED-ACCESS)
            
            ;; Event must be active
            (asserts! (get active event-info) ERR-EVENT-CURRENTLY-INACTIVE)
            
            ;; Cannot verify own attendance
            (asserts! (not (is-eq participant tx-sender)) ERR-INVALID-PARTICIPANT-ADDRESS)
            
            ;; Attendance must not already be verified
            (asserts! (not (get verified attendance)) ERR-ATTENDANCE-ALREADY-VERIFIED)
            
            ;; Participant must have checked in
            (asserts! (> (get check-in-block attendance) u0) ERR-MISSING-CHECK-IN-RECORD)

            ;; Mark attendance as verified
            (map-set attendance-records
                {event-id: event-id, participant: participant}
                (merge attendance {verified: true}))

            ;; Record verification metadata
            (map-set verification-metadata
                {event-id: event-id, participant: participant}
                {
                    verifier: tx-sender,
                    verified-at-block: block-height
                })
            (ok true))))

;; Claims reward for verified attendance
;; Automatically calculates base reward plus bonus if minimum duration met
;; Returns total reward amount claimed
(define-public (claim-reward (event-id uint))
    (let ((event-info (unwrap! (get-event-details event-id) ERR-EVENT-NOT-FOUND))
          (attendance (unwrap! (get-attendance-record event-id tx-sender) ERR-EVENT-NOT-FOUND)))
        (begin
            ;; Event must be finished
            (asserts! (> block-height (get end-block event-info)) ERR-EVENT-NOT-FINISHED)
            
            ;; Attendance must be verified
            (asserts! (get verified attendance) ERR-UNAUTHORIZED-ACCESS)
            
            ;; Reward not already claimed
            (asserts! (is-none (get-claim-details event-id tx-sender)) ERR-REWARD-ALREADY-CLAIMED)

            ;; Calculate reward amount
            (let ((base-amount (get base-reward event-info))
                  (bonus-amount (if (>= (get attendance-duration attendance)
                                      (get min-attendance-blocks event-info))
                                  (get bonus-reward event-info)
                                  u0))
                  (total-reward (+ base-amount bonus-amount)))

                ;; Ensure sufficient treasury balance
                (asserts! (<= total-reward (var-get treasury-stx-balance)) ERR-INSUFFICIENT-TREASURY-BALANCE)
                
                ;; Transfer reward to participant
                (try! (as-contract (stx-transfer? total-reward tx-sender tx-sender)))
                
                ;; Update treasury balance
                (var-set treasury-stx-balance (- (var-get treasury-stx-balance) total-reward))

                ;; Record reward claim
                (map-set claimed-rewards
                    {event-id: event-id, participant: tx-sender}
                    {
                        amount-claimed: total-reward,
                        claimed-at-block: block-height,
                        reward-tier: (if (> bonus-amount u0) u2 u1)
                    })
                (ok total-reward)))))

;; Adds a new authorized verifier
;; Only callable by contract administrator
(define-public (add-verifier (verifier principal))
    (begin
        ;; Only admin can authorize verifiers
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED-ACCESS)
        
        ;; Cannot authorize burn address
        (asserts! (not (is-eq verifier burn-address)) ERR-INVALID-PRINCIPAL-ADDRESS)
        
        ;; Verifier must not already be authorized
        (asserts! (not (default-to false (map-get? authorized-verifiers verifier))) ERR-VERIFIER-ALREADY-AUTHORIZED)
        
        ;; Authorize verifier
        (map-set authorized-verifiers verifier true)
        (ok true)))

;; Removes verifier authorization
;; Only callable by contract administrator
(define-public (remove-verifier (verifier principal))
    (begin
        ;; Only admin can remove verifiers
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED-ACCESS)
        
        ;; Cannot operate on burn address
        (asserts! (not (is-eq verifier burn-address)) ERR-INVALID-PRINCIPAL-ADDRESS)
        
        ;; Verifier must be currently authorized
        (asserts! (default-to false (map-get? authorized-verifiers verifier)) ERR-VERIFIER-NOT-AUTHORIZED)
        
        ;; Revoke authorization
        (map-set authorized-verifiers verifier false)
        (ok true)))

;; Deposits STX into treasury for reward distribution
;; Anyone can contribute to the treasury
(define-public (deposit-funds (amount uint))
    (begin
        ;; Amount must be positive
        (asserts! (> amount u0) ERR-INVALID-DEPOSIT-AMOUNT)
        
        ;; Sender must have sufficient balance
        (asserts! (<= amount (stx-get-balance tx-sender)) ERR-INVALID-DEPOSIT-AMOUNT)
        
        ;; Transfer STX to contract
        (let ((transfer-result (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))))
            (begin
                ;; Update treasury balance
                (var-set treasury-stx-balance (+ (var-get treasury-stx-balance) amount))
                (ok true)))))

;; Withdraws STX from treasury
;; Only callable by contract administrator
(define-public (withdraw-funds (amount uint))
    (begin
        ;; Only admin can withdraw
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-UNAUTHORIZED-ACCESS)
        
        ;; Sufficient treasury balance required
        (asserts! (<= amount (var-get treasury-stx-balance)) ERR-INSUFFICIENT-TREASURY-BALANCE)
        
        ;; Transfer STX to admin
        (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
        
        ;; Update treasury balance
        (var-set treasury-stx-balance (- (var-get treasury-stx-balance) amount))
        (ok true)))