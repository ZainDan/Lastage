;; Lastage - Theater Ticket Exchange with Anti-Scalping Measures
;; A decentralized ticket marketplace that prevents price gouging and scalping
;; while ensuring fair access to theater events.

;; ============================================================================
;; Constants and Error Codes
;; ============================================================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-PRICE (err u101))
(define-constant ERR-TICKET-NOT-FOUND (err u102))
(define-constant ERR-TICKET-ALREADY-SOLD (err u103))
(define-constant ERR-INVALID-LISTING (err u104))
(define-constant ERR-PRICE-CAP-EXCEEDED (err u105))
(define-constant ERR-TRANSFER-FAILED (err u106))
(define-constant ERR-EVENT-NOT-FOUND (err u107))
(define-constant ERR-EVENT-EXPIRED (err u108))
(define-constant ERR-INVALID-PARAMETERS (err u109))
(define-constant ERR-COOLDOWN-ACTIVE (err u110))
(define-constant ERR-MAX-RESALES-REACHED (err u111))
(define-constant ERR-BUYER-BANNED (err u112))
(define-constant ERR-ALREADY-VERIFIED (err u113))

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Anti-scalping constants
(define-constant MAX-PRICE-MULTIPLIER u200) ;; 200% of original price max
(define-constant MIN-PRICE-MULTIPLIER u50)  ;; 50% of original price min
(define-constant RESALE-COOLDOWN-BLOCKS u144) ;; ~24 hours (10 min blocks)
(define-constant MAX-RESALES u3) ;; Maximum times a ticket can be resold
(define-constant PLATFORM-FEE-BASIS-POINTS u250) ;; 2.5% platform fee

;; ============================================================================
;; Data Variables
;; ============================================================================

(define-data-var event-nonce uint u0)
(define-data-var ticket-nonce uint u0)
(define-data-var listing-nonce uint u0)
(define-data-var emergency-pause bool false)

;; ============================================================================
;; Data Maps
;; ============================================================================

;; Event details
(define-map events
    uint ;; event-id
    {
        organizer: principal,
        name: (string-ascii 100),
        venue: (string-ascii 100),
        event-date: uint, ;; Block height when event occurs
        total-tickets: uint,
        tickets-sold: uint,
        base-price: uint,
        is-active: bool,
        created-at: uint
    }
)

;; Ticket ownership and metadata
(define-map tickets
    uint ;; ticket-id
    {
        event-id: uint,
        owner: principal,
        original-owner: principal,
        seat-info: (string-ascii 50),
        purchase-price: uint,
        original-price: uint,
        resale-count: uint,
        last-transfer-block: uint,
        is-used: bool,
        verification-code: (optional (buff 32))
    }
)

;; Active resale listings
(define-map listings
    uint ;; listing-id
    {
        ticket-id: uint,
        seller: principal,
        asking-price: uint,
        listed-at: uint,
        is-active: bool
    }
)

;; User reputation and banning
(define-map user-stats
    principal
    {
        tickets-purchased: uint,
        tickets-sold: uint,
        total-spent: uint,
        total-earned: uint,
        is-banned: bool,
        reputation-score: uint
    }
)

;; Event organizer verification
(define-map verified-organizers
    principal
    bool
)

;; Price history for analytics
(define-map ticket-price-history
    uint ;; ticket-id
    (list 10 {price: uint, block: uint})
)

;; ============================================================================
;; Private Helper Functions
;; ============================================================================

(define-private (calculate-platform-fee (amount uint))
    (/ (* amount PLATFORM-FEE-BASIS-POINTS) u10000)
)

(define-private (is-within-price-cap (original-price uint) (asking-price uint))
    (and
        (<= asking-price (* original-price MAX-PRICE-MULTIPLIER (/ u100)))
        (>= asking-price (* original-price MIN-PRICE-MULTIPLIER (/ u100)))
    )
)

(define-private (is-cooldown-expired (last-transfer uint))
    (>= (- stacks-block-height last-transfer) RESALE-COOLDOWN-BLOCKS)
)

(define-private (update-user-stats-buy (buyer principal) (amount uint))
    (let
        (
            (current-stats (default-to 
                {tickets-purchased: u0, tickets-sold: u0, total-spent: u0, 
                 total-earned: u0, is-banned: false, reputation-score: u100}
                (map-get? user-stats buyer)))
        )
        (map-set user-stats buyer
            (merge current-stats {
                tickets-purchased: (+ (get tickets-purchased current-stats) u1),
                total-spent: (+ (get total-spent current-stats) amount),
                reputation-score: (+ (get reputation-score current-stats) u1)
            })
        )
    )
)

(define-private (update-user-stats-sell (seller principal) (amount uint))
    (let
        (
            (current-stats (default-to 
                {tickets-purchased: u0, tickets-sold: u0, total-spent: u0, 
                 total-earned: u0, is-banned: false, reputation-score: u100}
                (map-get? user-stats seller)))
        )
        (map-set user-stats seller
            (merge current-stats {
                tickets-sold: (+ (get tickets-sold current-stats) u1),
                total-earned: (+ (get total-earned current-stats) amount),
                reputation-score: (+ (get reputation-score current-stats) u2)
            })
        )
    )
)

;; ============================================================================
;; Public Functions - Event Management
;; ============================================================================

;; Create a new event (organizer function)
(define-public (create-event 
    (name (string-ascii 100))
    (venue (string-ascii 100))
    (event-date uint)
    (total-tickets uint)
    (base-price uint))
    (let
        (
            (event-id (var-get event-nonce))
        )
        ;; Validation
        (asserts! (not (var-get emergency-pause)) ERR-NOT-AUTHORIZED)
        (asserts! (> total-tickets u0) ERR-INVALID-PARAMETERS)
        (asserts! (> base-price u0) ERR-INVALID-PARAMETERS)
        (asserts! (> event-date stacks-block-height) ERR-INVALID-PARAMETERS)
        
        ;; Create event
        (map-set events event-id {
            organizer: tx-sender,
            name: name,
            venue: venue,
            event-date: event-date,
            total-tickets: total-tickets,
            tickets-sold: u0,
            base-price: base-price,
            is-active: true,
            created-at: stacks-block-height
        })
        
        ;; Increment nonce
        (var-set event-nonce (+ event-id u1))
        
        (ok event-id)
    )
)

;; Mint initial ticket (organizer only)
(define-public (mint-ticket
    (event-id uint)
    (buyer principal)
    (seat-info (string-ascii 50)))
    (let
        (
            (event (unwrap! (map-get? events event-id) ERR-EVENT-NOT-FOUND))
            (ticket-id (var-get ticket-nonce))
            (base-price (get base-price event))
        )
        ;; Validation
        (asserts! (not (var-get emergency-pause)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq tx-sender (get organizer event)) ERR-NOT-AUTHORIZED)
        (asserts! (get is-active event) ERR-EVENT-NOT-FOUND)
        (asserts! (< (get tickets-sold event) (get total-tickets event)) ERR-INVALID-PARAMETERS)
        (asserts! (> (get event-date event) stacks-block-height) ERR-EVENT-EXPIRED)
        
        ;; Payment transfer
        (try! (stx-transfer? base-price buyer (get organizer event)))
        
        ;; Create ticket
        (map-set tickets ticket-id {
            event-id: event-id,
            owner: buyer,
            original-owner: buyer,
            seat-info: seat-info,
            purchase-price: base-price,
            original-price: base-price,
            resale-count: u0,
            last-transfer-block: stacks-block-height,
            is-used: false,
            verification-code: none
        })
        
        ;; Update event
        (map-set events event-id
            (merge event {tickets-sold: (+ (get tickets-sold event) u1)})
        )
        
        ;; Update user stats
        (update-user-stats-buy buyer base-price)
        
        ;; Increment nonce
        (var-set ticket-nonce (+ ticket-id u1))
        
        (ok ticket-id)
    )
)

;; ============================================================================
;; Public Functions - Ticket Resale
;; ============================================================================

;; List ticket for resale
(define-public (list-ticket-for-resale
    (ticket-id uint)
    (asking-price uint))
    (let
        (
            (ticket (unwrap! (map-get? tickets ticket-id) ERR-TICKET-NOT-FOUND))
            (event (unwrap! (map-get? events (get event-id ticket)) ERR-EVENT-NOT-FOUND))
            (listing-id (var-get listing-nonce))
            (user (default-to 
                {tickets-purchased: u0, tickets-sold: u0, total-spent: u0, 
                 total-earned: u0, is-banned: false, reputation-score: u100}
                (map-get? user-stats tx-sender)))
        )
        ;; Validation
        (asserts! (not (var-get emergency-pause)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq tx-sender (get owner ticket)) ERR-NOT-AUTHORIZED)
        (asserts! (not (get is-used ticket)) ERR-TICKET-ALREADY-SOLD)
        (asserts! (not (get is-banned user)) ERR-BUYER-BANNED)
        (asserts! (> (get event-date event) stacks-block-height) ERR-EVENT-EXPIRED)
        (asserts! (< (get resale-count ticket) MAX-RESALES) ERR-MAX-RESALES-REACHED)
        (asserts! (is-cooldown-expired (get last-transfer-block ticket)) ERR-COOLDOWN-ACTIVE)
        (asserts! (is-within-price-cap (get original-price ticket) asking-price) ERR-PRICE-CAP-EXCEEDED)
        (asserts! (> asking-price u0) ERR-INVALID-PRICE)
        
        ;; Create listing
        (map-set listings listing-id {
            ticket-id: ticket-id,
            seller: tx-sender,
            asking-price: asking-price,
            listed-at: stacks-block-height,
            is-active: true
        })
        
        ;; Increment nonce
        (var-set listing-nonce (+ listing-id u1))
        
        (ok listing-id)
    )
)

;; Purchase ticket from resale listing
(define-public (purchase-resale-ticket (listing-id uint))
    (let
        (
            (listing (unwrap! (map-get? listings listing-id) ERR-INVALID-LISTING))
            (ticket (unwrap! (map-get? tickets (get ticket-id listing)) ERR-TICKET-NOT-FOUND))
            (event (unwrap! (map-get? events (get event-id ticket)) ERR-EVENT-NOT-FOUND))
            (asking-price (get asking-price listing))
            (platform-fee (calculate-platform-fee asking-price))
            (seller-proceeds (- asking-price platform-fee))
            (buyer-stats (default-to 
                {tickets-purchased: u0, tickets-sold: u0, total-spent: u0, 
                 total-earned: u0, is-banned: false, reputation-score: u100}
                (map-get? user-stats tx-sender)))
        )
        ;; Validation
        (asserts! (not (var-get emergency-pause)) ERR-NOT-AUTHORIZED)
        (asserts! (get is-active listing) ERR-INVALID-LISTING)
        (asserts! (not (get is-banned buyer-stats)) ERR-BUYER-BANNED)
        (asserts! (is-eq (get owner ticket) (get seller listing)) ERR-NOT-AUTHORIZED)
        (asserts! (> (get event-date event) stacks-block-height) ERR-EVENT-EXPIRED)
        (asserts! (not (is-eq tx-sender (get seller listing))) ERR-NOT-AUTHORIZED)
        
        ;; Transfer payment to seller
        (try! (stx-transfer? seller-proceeds tx-sender (get seller listing)))
        
        ;; Transfer platform fee to contract owner
        (try! (stx-transfer? platform-fee tx-sender CONTRACT-OWNER))
        
        ;; Update ticket ownership
        (map-set tickets (get ticket-id listing)
            (merge ticket {
                owner: tx-sender,
                purchase-price: asking-price,
                resale-count: (+ (get resale-count ticket) u1),
                last-transfer-block: stacks-block-height
            })
        )
        
        ;; Deactivate listing
        (map-set listings listing-id
            (merge listing {is-active: false})
        )
        
        ;; Update user statistics
        (update-user-stats-buy tx-sender asking-price)
        (update-user-stats-sell (get seller listing) seller-proceeds)
        
        (ok true)
    )
)

;; Cancel listing
(define-public (cancel-listing (listing-id uint))
    (let
        (
            (listing (unwrap! (map-get? listings listing-id) ERR-INVALID-LISTING))
        )
        ;; Validation
        (asserts! (is-eq tx-sender (get seller listing)) ERR-NOT-AUTHORIZED)
        (asserts! (get is-active listing) ERR-INVALID-LISTING)
        
        ;; Deactivate listing
        (map-set listings listing-id
            (merge listing {is-active: false})
        )
        
        (ok true)
    )
)

;; ============================================================================
;; Public Functions - Ticket Verification
;; ============================================================================

;; Generate verification code for ticket (organizer only)
(define-public (generate-verification-code 
    (ticket-id uint)
    (code (buff 32)))
    (let
        (
            (ticket (unwrap! (map-get? tickets ticket-id) ERR-TICKET-NOT-FOUND))
            (event (unwrap! (map-get? events (get event-id ticket)) ERR-EVENT-NOT-FOUND))
        )
        ;; Validation
        (asserts! (is-eq tx-sender (get organizer event)) ERR-NOT-AUTHORIZED)
        (asserts! (is-none (get verification-code ticket)) ERR-ALREADY-VERIFIED)
        
        ;; Set verification code
        (map-set tickets ticket-id
            (merge ticket {verification-code: (some code)})
        )
        
        (ok true)
    )
)

;; Verify and use ticket (organizer only at venue)
(define-public (verify-and-use-ticket
    (ticket-id uint)
    (verification-code (buff 32)))
    (let
        (
            (ticket (unwrap! (map-get? tickets ticket-id) ERR-TICKET-NOT-FOUND))
            (event (unwrap! (map-get? events (get event-id ticket)) ERR-EVENT-NOT-FOUND))
            (stored-code (unwrap! (get verification-code ticket) ERR-INVALID-PARAMETERS))
        )
        ;; Validation
        (asserts! (is-eq tx-sender (get organizer event)) ERR-NOT-AUTHORIZED)
        (asserts! (not (get is-used ticket)) ERR-TICKET-ALREADY-SOLD)
        (asserts! (is-eq verification-code stored-code) ERR-NOT-AUTHORIZED)
        
        ;; Mark ticket as used
        (map-set tickets ticket-id
            (merge ticket {is-used: true})
        )
        
        (ok true)
    )
)

;; ============================================================================
;; Public Functions - Admin & Moderation
;; ============================================================================

;; Emergency pause
(define-public (set-emergency-pause (paused bool))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (var-set emergency-pause paused)
        (ok true)
    )
)

;; Ban/unban user
(define-public (set-user-ban (user principal) (banned bool))
    (let
        (
            (current-stats (default-to 
                {tickets-purchased: u0, tickets-sold: u0, total-spent: u0, 
                 total-earned: u0, is-banned: false, reputation-score: u100}
                (map-get? user-stats user)))
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        
        (map-set user-stats user
            (merge current-stats {is-banned: banned})
        )
        
        (ok true)
    )
)

;; Verify organizer
(define-public (verify-organizer (organizer principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (map-set verified-organizers organizer true)
        (ok true)
    )
)

;; ============================================================================
;; Read-Only Functions
;; ============================================================================

(define-read-only (get-event (event-id uint))
    (map-get? events event-id)
)

(define-read-only (get-ticket (ticket-id uint))
    (map-get? tickets ticket-id)
)

(define-read-only (get-listing (listing-id uint))
    (map-get? listings listing-id)
)

(define-read-only (get-user-stats (user principal))
    (map-get? user-stats user)
)

(define-read-only (is-organizer-verified (organizer principal))
    (default-to false (map-get? verified-organizers organizer))
)

(define-read-only (calculate-resale-price-range (ticket-id uint))
    (match (map-get? tickets ticket-id)
        ticket 
            (let
                (
                    (original-price (get original-price ticket))
                )
                (ok {
                    min-price: (/ (* original-price MIN-PRICE-MULTIPLIER) u100),
                    max-price: (/ (* original-price MAX-PRICE-MULTIPLIER) u100)
                })
            )
        ERR-TICKET-NOT-FOUND
    )
)

(define-read-only (get-ticket-resale-eligibility (ticket-id uint))
    (match (map-get? tickets ticket-id)
        ticket
            (let
                (
                    (event (unwrap! (map-get? events (get event-id ticket)) ERR-EVENT-NOT-FOUND))
                    (cooldown-ok (is-cooldown-expired (get last-transfer-block ticket)))
                    (resales-ok (< (get resale-count ticket) MAX-RESALES))
                    (not-expired (> (get event-date event) stacks-block-height))
                    (not-used (not (get is-used ticket)))
                )
                (ok {
                    eligible: (and cooldown-ok resales-ok not-expired not-used),
                    cooldown-remaining: (if cooldown-ok u0 
                        (- RESALE-COOLDOWN-BLOCKS (- stacks-block-height (get last-transfer-block ticket)))),
                    resales-remaining: (- MAX-RESALES (get resale-count ticket)),
                    blocks-until-event: (if not-expired (- (get event-date event) stacks-block-height) u0)
                })
            )
        ERR-TICKET-NOT-FOUND
    )
)

(define-read-only (get-platform-fee-for-price (price uint))
    (ok (calculate-platform-fee price))
)

;; Get contract state
(define-read-only (get-contract-info)
    (ok {
        event-count: (var-get event-nonce),
        ticket-count: (var-get ticket-nonce),
        listing-count: (var-get listing-nonce),
        emergency-pause: (var-get emergency-pause),
        max-price-multiplier: MAX-PRICE-MULTIPLIER,
        min-price-multiplier: MIN-PRICE-MULTIPLIER,
        resale-cooldown: RESALE-COOLDOWN-BLOCKS,
        max-resales: MAX-RESALES,
        platform-fee-bps: PLATFORM-FEE-BASIS-POINTS
    })
)