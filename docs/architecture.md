# Remote Waitlist Manager — Architecture

## 1. Architectural goal

Build the smallest architecture that:

- Meets every assignment requirement
- Preserves queue and capacity correctness under concurrent requests
- Keeps the diner experience simple
- Is easy for a reviewer to run and understand
- Can be changed safely through automated tests

This is a single-restaurant take-home application, not a general restaurant platform. The design should therefore favor clear boundaries over infrastructure complexity.

---

## 2. System overview

The application uses:

- Ruby on Rails for routing, business operations, persistence, and HTML rendering
- PostgreSQL as the authoritative data store
- Server-rendered ERB views
- HTMX for polling and partial HTML replacement
- Docker Compose for local execution

```text
Browser
  |
  | HTTP requests
  v
Rails controllers
  |
  v
Application services
  |
  v
Active Record models
  |
  v
PostgreSQL
```

The browser does not own queue state or capacity calculations.

Every meaningful state transition is validated and persisted by the Rails server.

---

## 3. Rendering approach

The application uses server-rendered HTML rather than a single-page application.

Rails returns:

- Full HTML pages for initial navigation
- HTML fragments for HTMX polling and actions

HTMX enhances the server-rendered experience without introducing a client-side application state layer.

Example flow:

```text
GET /parties/:public_token
  → Rails renders the full party status page

GET /parties/:public_token/status
  → Rails reconciles current state
  → Rails renders a status partial
  → HTMX replaces the existing status region
```

The application remains usable as a normal server-rendered Rails application. HTMX is responsible only for progressively updating selected page regions.

---

## 4. Main user flow

### Join

```text
GET /
  → display join form

POST /parties
  → validate input
  → create waiting party
  → reconcile queue readiness
  → redirect to durable party URL
```

### View status

```text
GET /parties/:public_token
  → locate party
  → reconcile expired services and queue readiness
  → render current state
```

### Poll status

```text
GET /parties/:public_token/status
  → reconcile current system state
  → render only the status partial
```

### Check in

```text
POST /parties/:public_token/check_in
  → begin database transaction
  → acquire shared restaurant lock
  → reconcile current state
  → verify party is ready
  → verify capacity remains available
  → transition party to in_service
  → set checked_in_at and completes_at
  → commit
  → render or redirect to updated status
```

---

## 5. Application boundaries

The application is divided into four main responsibilities.

### Controllers

Controllers handle HTTP concerns:

- Reading request parameters
- Locating records
- Calling application services
- Selecting responses
- Redirecting or rendering
- Returning appropriate status codes

Controllers must not contain queue algorithms or seat calculations.

Possible controllers:

```text
PartiesController
PartyStatusesController
CheckInsController
```

The exact controller structure may be simplified during implementation if fewer controllers remain clearer.

### Application services

Application services coordinate business operations that involve multiple records, timing, or transactions.

Likely services:

```text
JoinWaitlist
ReconcileWaitlist
CheckInParty
```

These names are provisional. We should not create service objects merely for style; each service should represent a meaningful use case or transactional boundary.

### Models

Models represent persisted domain entities and local rules.

Likely models:

```text
Party
Restaurant
```

Models are responsible for:

- Validations
- Associations
- State representation
- Query scopes
- Small domain calculations
- Local transition predicates

Models should not silently coordinate broad queue changes across unrelated records.

### Views

Views render server-authoritative state.

Views may decide how a known state is presented, but they must not decide whether a transition is valid.

For example:

```text
Party state == ready
  → render Check-in button
```

The button visibility improves the experience, but the server must still reject an invalid Check-in request.

---

## 6. Persistence model

### Restaurant

A single restaurant record provides a shared locking target for capacity-sensitive operations.

Possible fields:

```text
restaurants
  id
  created_at
  updated_at
```

The capacity remains hardcoded in application code:

```ruby
CAPACITY = 10
```

The record exists primarily to serialize operations affecting restaurant-wide capacity.

This avoids relying on a lock against one individual party row when multiple different parties attempt to check in concurrently.

### Party

Possible fields:

```text
parties
  id
  restaurant_id
  public_token
  name
  party_size
  status
  joined_at
  ready_at
  checked_in_at
  completes_at
  completed_at
  created_at
  updated_at
```

Expected indexes:

- Unique index on `public_token`
- Index supporting queue order
- Index supporting active-service expiration queries
- Index on `restaurant_id`
- Possibly a compound index involving restaurant and status

We will decide exact indexes when writing the migration and examining the queries they support.

---

## 7. Party state machine

The permitted lifecycle is:

```text
waiting → ready → in_service → completed
```

### waiting

The party is in the queue.

### ready

The party is the first waiting party and sufficient seats are available.

A ready party does not yet consume capacity.

### in_service

The diner has checked in successfully.

The party consumes seats from `checked_in_at` until `completes_at`.

### completed

The service period has elapsed.

The party no longer consumes capacity.

Transitions must occur through explicit application operations.

A model enum alone does not guarantee valid transitions, so services and tests must enforce the lifecycle.

---

## 8. Capacity calculation

Available capacity is derived rather than stored:

```text
occupied seats
  = sum of party_size for in_service parties

available seats
  = 10 - occupied seats
```

This avoids maintaining a separate mutable seat counter that could drift from the party records.

The calculation must occur inside the same transaction and shared lock used for capacity-sensitive transitions.

---

## 9. Concurrency strategy

The most important invariant is:

```text
sum of party sizes currently in service <= 10
```

Two separate parties may try to check in at approximately the same time.

Locking only each party row would not be sufficient because the requests could lock different rows and both observe the same available capacity.

The planned strategy is:

1. Begin a PostgreSQL transaction.
2. Lock the single Restaurant row.
3. Reconcile completed services.
4. Calculate occupied seats from authoritative records.
5. Reload and verify the target party state.
6. Check whether the party still fits.
7. Transition the party to `in_service`.
8. Commit the transaction.

Pseudo-code:

```ruby
restaurant.with_lock do
  ReconcileWaitlist.call(restaurant:)

  party.reload

  raise InvalidTransition unless party.ready?

  occupied_seats = restaurant.parties.in_service.sum(:party_size)
  available_seats = Restaurant::CAPACITY - occupied_seats

  raise InsufficientCapacity if party.party_size > available_seats

  party.update!(
    status: :in_service,
    checked_in_at: Time.current,
    completes_at: Time.current + party.service_duration
  )
end
```

The final implementation may differ after testing Rails transaction and locking behavior, but it must preserve a shared serialization point.

---

## 10. Queue reconciliation

Queue reconciliation brings persisted state in line with current server time and capacity.

Within the restaurant lock, reconciliation performs:

1. Find in-service parties whose `completes_at <= current time`.
2. Mark those parties completed.
3. Calculate currently available seats.
4. Find the first waiting party by deterministic FIFO order.
5. Mark that party ready if it fits.
6. Do not skip it if it does not fit.

Pseudo-code:

```text
complete expired services

if no party is currently ready:
  first_waiting_party = first waiting party by joined_at and id

  if first_waiting_party fits available seats:
    mark first_waiting_party ready
```

Only one party should normally be ready at a time under strict FIFO behavior.

This reduces ambiguity around which diner may check in next.

---

## 11. Completion processing

The initial architecture uses request-driven reconciliation.

Reconciliation runs during relevant requests such as:

- Joining the waitlist
- Loading a party status page
- Polling a party status fragment
- Attempting Check-in

Because status pages poll periodically, expired services will usually be detected shortly after their completion time while the application is in use.

Advantages:

- No Redis dependency
- No separate worker process
- No job scheduling infrastructure
- Easy local setup
- Appropriate for a small take-home application

Trade-off:

- If no requests occur, an expired party remains persisted as `in_service` until the next request triggers reconciliation.

This does not change the effective business result because reconciliation uses timestamps. The next relevant request will immediately recognize that the service has ended before making a capacity decision.

A production system with external notifications or strict real-time guarantees would likely use scheduled background jobs or event processing.

---

## 12. Party identity across sessions

Each party receives a unique, unguessable public token.

Example:

```text
/parties/01KABCDEF...
```

The token allows the same party status to be opened in another browser session without requiring an account.

Requirements:

- Token must not expose sequential database IDs
- Token must be unique
- Unknown tokens must return a safe not-found response
- Party data exposed through the URL must remain minimal
- No sensitive personal information should appear in the URL

A cookie may remember the latest party URL as a convenience feature, but the durable URL is the main cross-session mechanism.

---

## 13. Time handling

The server is authoritative for all lifecycle timing.

At Check-in:

```text
checked_in_at = current server time
completes_at = checked_in_at + party_size × 3 seconds
```

The browser may display a countdown, but it must derive that display from `completes_at`.

Refreshing the page or opening it in another browser therefore produces the same service state.

Tests should use Rails time helpers rather than real waits wherever possible.

---

## 14. Validation and error handling

Expected validation rules:

- Name is required
- Name has a reasonable maximum length
- Party size is an integer
- Party size is between 1 and 10

Expected domain failures:

- Unknown party token
- Premature Check-in
- Repeated Check-in
- Stale Check-in request
- Capacity changed before transaction completed

User-facing failures should be understandable and should not expose internal exceptions.

Invalid state-changing requests should be rejected by the server even if the normal UI would not display the relevant action.

---

## 15. Testing architecture

Testing will focus on business risk.

### Model tests

Cover:

- Validation
- Status representation
- Service-duration calculation
- Useful scopes

### Service tests

Cover:

- Joining
- Queue reconciliation
- Strict FIFO behavior
- Valid and invalid Check-in transitions
- Expiration and completion
- Idempotent reconciliation

### Request tests

Cover:

- Form submission
- Durable token access
- Status fragment responses
- Unknown token handling
- Unauthorized state transitions

### Concurrency tests

Cover:

- Two parties attempting Check-in concurrently
- Capacity remaining at or below 10
- Repeated Check-in requests
- State being re-evaluated inside the transaction

### System tests

Cover the diner journey:

```text
join
→ wait
→ become ready
→ check in
→ view countdown
→ complete
```

Also cover opening the same party URL in an independent browser session.

---

## 16. Docker architecture

Docker Compose will provide at least:

```text
web
db
```

### web

Runs the Rails application.

### db

Runs PostgreSQL with a persistent development volume.

The reviewer-facing startup command must remain:

```bash
docker compose up
```

Database setup should happen automatically or through one clearly documented initial command if automatic setup proves unreliable.

The final submission must be verified from a clean state:

```bash
docker compose down --volumes
docker compose build --no-cache
docker compose up
```

---

## 17. Deliberately excluded infrastructure

The initial architecture does not require:

- Redis
- Sidekiq
- WebSockets
- Action Cable
- A separate frontend application
- A client-side state-management library
- An external authentication provider
- A separate API server
- Kubernetes
- Cloud deployment configuration

These tools could be valid in a larger production system, but they would increase setup and maintenance cost without materially improving this assignment.

---

## 18. Main architecture risks

### Race conditions during Check-in

Mitigation:

- Shared restaurant lock
- Transactional state revalidation
- Concurrency tests

### Queue order becoming nondeterministic

Mitigation:

- Order by `joined_at`
- Use `id` as a deterministic secondary key
- Add supporting database index

### Browser countdown disagreeing with the server

Mitigation:

- Persist `completes_at`
- Treat countdown as display-only
- Reconcile on every relevant server request

### Request-driven completion appearing delayed

Mitigation:

- Poll status periodically
- Reconcile before all capacity decisions
- Explain the trade-off in the README

### Public tokens being guessed

Mitigation:

- Use cryptographically strong random identifiers
- Enforce uniqueness in PostgreSQL
- Do not expose numeric primary keys

---

## 19. Definition of architectural success

The architecture is successful when:

- A reviewer can understand the main system flow quickly
- Queue behavior exists in one clear business layer
- HTTP and view code do not own business rules
- Capacity cannot be exceeded under concurrent requests
- Browser refreshes and independent sessions show consistent state
- The application starts through Docker Compose
- New behavior can be added without rewriting the existing flow
- The project does not contain infrastructure unsupported by an actual requirement
