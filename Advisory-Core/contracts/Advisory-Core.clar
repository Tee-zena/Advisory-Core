;; Advisory Core - Milestone-based Consulting with Escrow Automation
;; A smart contract for managing consulting agreements with milestone-based payments

;; Contract constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_STATUS (err u102))
(define-constant ERR_INSUFFICIENT_FUNDS (err u103))
(define-constant ERR_MILESTONE_NOT_READY (err u104))
(define-constant ERR_ALREADY_EXISTS (err u105))
(define-constant ERR_INVALID_PARAMS (err u106))

;; Data variables
(define-data-var next-project-id uint u1)
(define-data-var platform-fee-rate uint u250) ;; 2.5% (250/10000)

;; Project status constants
(define-constant STATUS_CREATED u0)
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_PAUSED u2)
(define-constant STATUS_COMPLETED u3)
(define-constant STATUS_CANCELLED u4)

;; Milestone status constants
(define-constant MILESTONE_PENDING u0)
(define-constant MILESTONE_IN_PROGRESS u1)
(define-constant MILESTONE_DELIVERED u2)
(define-constant MILESTONE_APPROVED u3)
(define-constant MILESTONE_DISPUTED u4)

;; Data structures
(define-map projects uint {
    client: principal,
    consultant: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    total-amount: uint,
    status: uint,
    created-at: uint,
    updated-at: uint
})

(define-map milestones uint {
    project-id: uint,
    milestone-index: uint,
    title: (string-ascii 100),
    description: (string-ascii 300),
    amount: uint,
    status: uint,
    due-date: uint,
    delivered-at: (optional uint),
    approved-at: (optional uint)
})

(define-map project-milestones uint (list 20 uint))
(define-map escrow-balances uint uint)
(define-map disputes uint {
    project-id: uint,
    milestone-id: uint,
    reason: (string-ascii 200),
    created-at: uint,
    resolved: bool
})

;; Private helper functions
(define-private (is-project-participant (project-id uint) (user principal))
    (match (map-get? projects project-id)
        project (or 
            (is-eq user (get client project))
            (is-eq user (get consultant project)))
        false))

(define-private (calculate-platform-fee (amount uint))
    (/ (* amount (var-get platform-fee-rate)) u10000))

(define-private (process-milestone-approval (milestone-id uint))
    (let (
        (milestone (unwrap! (map-get? milestones milestone-id) ERR_NOT_FOUND))
        (project (unwrap! (map-get? projects (get project-id milestone)) ERR_NOT_FOUND))
        (project-id (get project-id milestone))
        (escrow-balance (default-to u0 (map-get? escrow-balances project-id)))
        (milestone-amount (get amount milestone))
        (platform-fee (calculate-platform-fee milestone-amount))
        (consultant-payment (- milestone-amount platform-fee)))
        
        (asserts! (>= escrow-balance milestone-amount) ERR_INSUFFICIENT_FUNDS)
        
        ;; Update milestone status
        (map-set milestones milestone-id 
            (merge milestone {
                status: MILESTONE_APPROVED,
                approved-at: (some stacks-block-height)
            }))
        
        ;; Update escrow balance
        (map-set escrow-balances project-id (- escrow-balance milestone-amount))
        
        ;; Transfer payment to consultant
        (try! (as-contract (stx-transfer? consultant-payment tx-sender (get consultant project))))
        
        ;; Transfer platform fee to contract owner
        (try! (as-contract (stx-transfer? platform-fee tx-sender CONTRACT_OWNER)))
        
        (ok true)))

;; Public functions

;; Create a new consulting project
(define-public (create-project 
    (consultant principal)
    (title (string-ascii 100))
    (description (string-ascii 500))
    (total-amount uint))
    (let ((project-id (var-get next-project-id)))
        (asserts! (> total-amount u0) ERR_INVALID_PARAMS)
        (asserts! (not (is-eq tx-sender consultant)) ERR_INVALID_PARAMS)
        
        ;; Create project
        (map-set projects project-id {
            client: tx-sender,
            consultant: consultant,
            title: title,
            description: description,
            total-amount: total-amount,
            status: STATUS_CREATED,
            created-at: stacks-block-height,
            updated-at: stacks-block-height
        })
        
        ;; Initialize empty milestone list
        (map-set project-milestones project-id (list))
        
        ;; Increment project ID
        (var-set next-project-id (+ project-id u1))
        
        (ok project-id)))

;; Add milestone to project
(define-public (add-milestone
    (project-id uint)
    (title (string-ascii 100))
    (description (string-ascii 300))
    (amount uint)
    (due-date uint))
    (let (
        (project (unwrap! (map-get? projects project-id) ERR_NOT_FOUND))
        (milestone-id (+ (* project-id u1000) (len (default-to (list) (map-get? project-milestones project-id)))))
        (current-milestones (default-to (list) (map-get? project-milestones project-id))))
        
        ;; Only client can add milestones
        (asserts! (is-eq tx-sender (get client project)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status project) STATUS_CREATED) ERR_INVALID_STATUS)
        (asserts! (> amount u0) ERR_INVALID_PARAMS)
        (asserts! (> due-date stacks-block-height) ERR_INVALID_PARAMS)
        
        ;; Create milestone
        (map-set milestones milestone-id {
            project-id: project-id,
            milestone-index: (len current-milestones),
            title: title,
            description: description,
            amount: amount,
            status: MILESTONE_PENDING,
            due-date: due-date,
            delivered-at: none,
            approved-at: none
        })
        
        ;; Add to project milestone list
        (map-set project-milestones project-id 
            (unwrap! (as-max-len? (append current-milestones milestone-id) u20) ERR_INVALID_PARAMS))
        
        (ok milestone-id)))

;; Client funds the project escrow
(define-public (fund-project (project-id uint))
    (let ((project (unwrap! (map-get? projects project-id) ERR_NOT_FOUND)))
        ;; Only client can fund
        (asserts! (is-eq tx-sender (get client project)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status project) STATUS_CREATED) ERR_INVALID_STATUS)
        
        ;; Transfer funds to contract
        (try! (stx-transfer? (get total-amount project) tx-sender (as-contract tx-sender)))
        
        ;; Update escrow balance
        (map-set escrow-balances project-id (get total-amount project))
        
        ;; Update project status to active
        (map-set projects project-id 
            (merge project { 
                status: STATUS_ACTIVE, 
                updated-at: stacks-block-height 
            }))
        
        (ok true)))

;; Consultant marks milestone as delivered
(define-public (deliver-milestone (milestone-id uint))
    (let (
        (milestone (unwrap! (map-get? milestones milestone-id) ERR_NOT_FOUND))
        (project (unwrap! (map-get? projects (get project-id milestone)) ERR_NOT_FOUND)))
        
        ;; Only consultant can deliver
        (asserts! (is-eq tx-sender (get consultant project)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status milestone) MILESTONE_PENDING) ERR_INVALID_STATUS)
        (asserts! (is-eq (get status project) STATUS_ACTIVE) ERR_INVALID_STATUS)
        
        ;; Update milestone status
        (map-set milestones milestone-id 
            (merge milestone {
                status: MILESTONE_DELIVERED,
                delivered-at: (some stacks-block-height)
            }))
        
        (ok true)))

;; Client approves milestone and releases payment
(define-public (approve-milestone (milestone-id uint))
    (let (
        (milestone (unwrap! (map-get? milestones milestone-id) ERR_NOT_FOUND))
        (project (unwrap! (map-get? projects (get project-id milestone)) ERR_NOT_FOUND)))
        
        ;; Only client can approve
        (asserts! (is-eq tx-sender (get client project)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status milestone) MILESTONE_DELIVERED) ERR_INVALID_STATUS)
        
        ;; Process the approval
        (try! (process-milestone-approval milestone-id))
        
        (ok true)))

;; Create dispute for milestone
(define-public (create-dispute 
    (milestone-id uint)
    (reason (string-ascii 200)))
    (let (
        (milestone (unwrap! (map-get? milestones milestone-id) ERR_NOT_FOUND))
        (project (unwrap! (map-get? projects (get project-id milestone)) ERR_NOT_FOUND))
        (dispute-id (+ milestone-id u10000)))
        
        ;; Only project participants can create disputes
        (asserts! (is-project-participant (get project-id milestone) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status milestone) MILESTONE_DELIVERED) ERR_INVALID_STATUS)
        
        ;; Create dispute
        (map-set disputes dispute-id {
            project-id: (get project-id milestone),
            milestone-id: milestone-id,
            reason: reason,
            created-at: stacks-block-height,
            resolved: false
        })
        
        ;; Update milestone status to disputed
        (map-set milestones milestone-id 
            (merge milestone { status: MILESTONE_DISPUTED }))
        
        (ok dispute-id)))

;; Complete project (when all milestones are approved)
(define-public (complete-project (project-id uint))
    (let ((project (unwrap! (map-get? projects project-id) ERR_NOT_FOUND)))
        ;; Only client can complete project
        (asserts! (is-eq tx-sender (get client project)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status project) STATUS_ACTIVE) ERR_INVALID_STATUS)
        
        ;; Update project status
        (map-set projects project-id 
            (merge project { 
                status: STATUS_COMPLETED, 
                updated-at: stacks-block-height 
            }))
        
        (ok true)))

;; Emergency functions (contract owner only)
(define-public (resolve-dispute 
    (dispute-id uint)
    (should-approve bool))
    (let (
        (dispute (unwrap! (map-get? disputes dispute-id) ERR_NOT_FOUND))
        (milestone-id (get milestone-id dispute))
        (milestone (unwrap! (map-get? milestones milestone-id) ERR_NOT_FOUND)))
        
        ;; Only contract owner can resolve disputes
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (not (get resolved dispute)) ERR_INVALID_STATUS)
        
        ;; Mark dispute as resolved
        (map-set disputes dispute-id 
            (merge dispute { resolved: true }))
        
        ;; Handle resolution
        (if should-approve
            (process-milestone-approval milestone-id)
            (begin
                (map-set milestones milestone-id 
                    (merge milestone { 
                        status: MILESTONE_PENDING,
                        delivered-at: none
                    }))
                (ok true)))))

;; Read-only functions

;; Get project details
(define-read-only (get-project (project-id uint))
    (map-get? projects project-id))

;; Get milestone details
(define-read-only (get-milestone (milestone-id uint))
    (map-get? milestones milestone-id))

;; Get project milestones
(define-read-only (get-project-milestones (project-id uint))
    (map-get? project-milestones project-id))

;; Get escrow balance
(define-read-only (get-escrow-balance (project-id uint))
    (default-to u0 (map-get? escrow-balances project-id)))

;; Get dispute details
(define-read-only (get-dispute (dispute-id uint))
    (map-get? disputes dispute-id))

;; Get platform fee rate
(define-read-only (get-platform-fee-rate)
    (var-get platform-fee-rate))

;; Admin function to update platform fee (contract owner only)
(define-public (set-platform-fee-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (<= new-rate u1000) ERR_INVALID_PARAMS) ;; Max 10%
        (var-set platform-fee-rate new-rate)
        (ok true)))