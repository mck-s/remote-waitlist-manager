# Remote Waitlist Manager — Domain Model

## 1. Domain purpose

The domain model represents one restaurant waitlist.

Its responsibilities are to preserve:

- Queue order
- Restaurant capacity
- Valid party lifecycle transitions
- Service timing
- Cross-session party identity

The database is the authoritative source of truth.

---

## 2. Main entities

The initial domain contains two persisted entities:

```text
Restaurant
Party
```

### Restaurant

Represents the single restaurant and provides the shared transaction lock for capacity-sensitive operations.

### Party

Represents one group of diners from joining the queue through completing service.

---

## 3. Restaurant model

### Proposed table

```text
restaurants
  id
  created_at
  updated_at
```

The restaurant currently has no user-editable fields.

Its existence provides a single row that can be locked whenever an operation affects shared restaurant capacity or queue readiness.

### Hardcoded capacity

```ruby
class Restaurant < ApplicationRecord
  CAPACITY = 10
end
```

The assignment explicitly says capacity is hardcoded, so it should not initially be stored as configurable database data.

### Association

```ruby
class Restaurant < ApplicationRecord
  has_many :parties, dependent: :restrict_with_exception
end
```

We should not casually delete the restaurant while party records exist.

### Derived values

The restaurant may expose calculations such as:

```ruby
def occupied_seats
  parties.in_service.sum(:party_size)
end

def available_seats
  CAPACITY - occupied_seats
end
```

These methods are useful for reading state.

Capacity-sensitive decisions must still occur inside the shared restaurant lock.

---

## 4. Party model

### Proposed table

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

### Field meanings

| Field           | Purpose                                              |
| --------------- | ---------------------------------------------------- |
| `restaurant_id` | Associates the party with the single restaurant      |
| `public_token`  | Unguessable identifier used in the public status URL |
| `name`          | Diner-provided party name                            |
| `party_size`    | Number of seats required                             |
| `status`        | Current lifecycle state                              |
| `joined_at`     | Authoritative queue-entry time                       |
| `ready_at`      | Time the party became eligible to check in           |
| `checked_in_at` | Time service began                                   |
| `completes_at`  | Exact time service should finish                     |
| `completed_at`  | Time the completion transition was persisted         |

---

## 5. Party states

The allowed states are:

```text
waiting
ready
in_service
completed
```

Possible Rails representation:

```ruby
class Party < ApplicationRecord
  enum :status, {
    waiting: 0,
    ready: 1,
    in_service: 2,
    completed: 3
  }
end
```

An enum provides:

- Named state predicates
- Useful scopes
- Valid stored values

However, the enum alone does not enforce the lifecycle.

Code such as this would still be technically possible:

```ruby
party.update!(status: :completed)
```

Therefore, valid transitions must be controlled by explicit domain operations and tested separately.

---

## 6. State-transition rules

Allowed transitions:

```text
waiting → ready
ready → in_service
in_service → completed
```

Invalid examples:

```text
waiting → in_service
waiting → completed
ready → completed
completed → ready
completed → in_service
```

### Transition ownership

Each transition should have one clear owner.

| Transition               | Owner                |
| ------------------------ | -------------------- |
| `waiting → ready`        | Queue reconciliation |
| `ready → in_service`     | Check-in operation   |
| `in_service → completed` | Queue reconciliation |

Controllers and views must not directly update party status.

---

## 7. Party validations

### Name

Requirements:

- Required
- Leading and trailing whitespace removed
- Reasonable maximum length

Initial proposal:

```ruby
validates :name, presence: true, length: { maximum: 100 }
```

Possible normalization:

```ruby
normalizes :name, with: ->(value) { value.strip }
```

We should verify Rails 8.1 normalization behavior during implementation.

### Party size

Requirements:

- Required
- Integer
- At least 1
- At most 10

Initial proposal:

```ruby
validates :party_size,
  numericality: {
    only_integer: true,
    greater_than_or_equal_to: 1,
    less_than_or_equal_to: Restaurant::CAPACITY
  }
```

### Public token

Requirements:

- Present
- Unique

Application validation:

```ruby
validates :public_token, presence: true, uniqueness: true
```

Database protection:

```text
unique index on public_token
```

The unique database index is the authoritative protection against concurrent token collisions.

### Status

The party must always have a valid state.

The database should set a default of `waiting` and disallow null.

### Lifecycle timestamps

The application should enforce timestamp consistency through transition operations.

Examples:

- A waiting party should not have `checked_in_at`.
- An in-service party must have `checked_in_at` and `completes_at`.
- A completed party must have `completed_at`.

These may be tested as domain invariants rather than implemented as complex model validation callbacks.

---

## 8. Queue ordering

Queue order is strict FIFO.

Parties are ordered by:

```text
joined_at ascending
id ascending
```

The secondary `id` ordering resolves ties deterministically.

Suggested scope:

```ruby
scope :in_queue_order, -> { order(:joined_at, :id) }
```

The first eligible waiting party is:

```ruby
restaurant.parties.waiting.in_queue_order.first
```

A later party must not bypass the first waiting party merely because it is smaller.

---

## 9. Seat accounting

Only parties with status `in_service` occupy seats.

```text
occupied seats =
  sum of party_size for all in_service parties
```

The following states occupy zero seats:

- waiting
- ready
- completed

Available seats:

```text
10 - occupied seats
```

Available seats must never be negative.

---

## 10. Service duration

The assignment defines:

```text
3 seconds per person
```

The model may expose:

```ruby
SERVICE_SECONDS_PER_PERSON = 3

def service_duration
  party_size * SERVICE_SECONDS_PER_PERSON.seconds
end
```

Example:

```text
party_size = 4
service_duration = 12 seconds
```

At successful Check-in:

```ruby
now = Time.current

party.update!(
  status: :in_service,
  checked_in_at: now,
  completes_at: now + party.service_duration
)
```

The same `now` value should be reused so the timestamps remain internally consistent.

---

## 11. Public party identity

The public status URL must not expose the numeric database ID.

Example:

```text
/parties/01KABCDEF123...
```

Possible token implementations:

- UUID
- Secure random URL-safe token
- ULID

Initial recommendation:

```ruby
SecureRandom.urlsafe_base64(24)
```

Reasons:

- Built into Ruby
- Cryptographically strong
- URL-safe
- Does not require an additional dependency

Possible callback:

```ruby
before_validation :assign_public_token, on: :create
```

The final implementation should handle the extremely unlikely event of a database uniqueness collision.

---

## 12. Main domain operations

The application should expose business operations rather than allowing controllers to coordinate state manually.

### JoinWaitlist

Responsibility:

- Validate diner input
- Create a waiting party
- Assign `joined_at`
- Assign a public token
- Reconcile whether the new first party may become ready
- Return the created party

Possible interface:

```ruby
JoinWaitlist.call(
  restaurant:,
  name:,
  party_size:
)
```

### ReconcileWaitlist

Responsibility:

- Lock the restaurant when required
- Complete expired services
- Calculate current capacity
- Find the first waiting party
- Mark that party ready when it fits
- Preserve strict FIFO behavior
- Be safe to call repeatedly

Possible interface:

```ruby
ReconcileWaitlist.call(restaurant:, now: Time.current)
```

### CheckInParty

Responsibility:

- Lock the restaurant
- Reconcile current state
- Reload the target party
- Confirm it is ready
- Recalculate capacity
- Confirm it still fits
- Transition it to `in_service`
- Set service timestamps

Possible interface:

```ruby
CheckInParty.call(
  restaurant:,
  party:,
  now: Time.current
)
```

---

## 13. Reconciliation rules

Reconciliation should be idempotent.

Calling it twice with unchanged data and time must not produce additional changes.

### Step 1: Complete expired parties

Find parties where:

```text
status = in_service
and completes_at <= now
```

Transition them to:

```text
status = completed
completed_at = now
```

### Step 2: Calculate available seats

After expired parties are completed:

```text
available seats = 10 - occupied seats
```

### Step 3: Respect any existing ready party

If a party is already ready, reconciliation should not promote another party.

This keeps the queue unambiguous and prevents multiple parties from simultaneously receiving a Check-in action.

### Step 4: Inspect the first waiting party

Find only the first waiting party in deterministic queue order.

### Step 5: Promote if it fits

If:

```text
first party size <= available seats
```

transition it to:

```text
status = ready
ready_at = now
```

Otherwise, change nothing.

Do not inspect later parties.

---

## 14. Check-in rules

Check-in is permitted only when all conditions are true:

- The party exists
- The party belongs to the restaurant
- The party is currently ready
- No previous Check-in has completed
- Its party size still fits within available capacity
- The operation is executed inside the shared restaurant lock

A stale browser may still show a Check-in button after state changes elsewhere.

Therefore, button visibility is not authorization. The server must revalidate all conditions during the request.

---

## 15. Concurrency model

### Shared resource

Capacity is shared by all parties.

Therefore, concurrent Check-in operations must serialize against the same lock target.

### Lock target

The single Restaurant row is the lock target.

Conceptually:

```ruby
restaurant.with_lock do
  # complete expired services
  # calculate capacity
  # verify party
  # check in
end
```

Two concurrent Check-in requests must not both calculate capacity before either writes its result.

### Why party-row locking alone is insufficient

Suppose:

```text
Available seats: 4

Party A size: 4
Party B size: 4
```

If one request locks Party A and another locks Party B, both could independently observe four seats available.

Both could then enter service, producing eight occupied seats against four available seats.

Locking the shared Restaurant row ensures only one capacity decision occurs at a time.

---

## 16. Expected database constraints and indexes

### Restaurants

- Primary key
- No additional constraint initially required

### Parties

Likely constraints:

- `restaurant_id` not null
- `public_token` not null
- `name` not null
- `party_size` not null
- `status` not null
- `joined_at` not null
- Foreign key to restaurant
- Check constraint for party size between 1 and 10
- Unique index on public token

Likely indexes:

```text
unique(public_token)
restaurant_id
(restaurant_id, status, joined_at, id)
(restaurant_id, status, completes_at)
```

We should add indexes only after connecting them to actual queries.

---

## 17. Domain errors

Business operations should distinguish expected domain failures from unexpected system failures.

Possible errors:

```text
PartyNotFound
InvalidPartyTransition
PartyNotReady
InsufficientCapacity
```

These names are provisional.

Expected domain failures should produce understandable HTTP responses rather than generic server errors.

For example:

- Unknown token → 404
- Waiting party attempts Check-in → 422 or 409
- Repeated Check-in → 422 or 409

We will choose exact response semantics when designing the controllers.

---

## 18. Testing implications

The domain model must support tests for:

### Validations

- Blank name
- Excessively long name
- Non-integer party size
- Party size below 1
- Party size above 10
- Duplicate public token

### Queue order

- Earlier party comes first
- ID breaks equal timestamp ties
- Later smaller party cannot skip ahead

### Transitions

- Waiting becomes ready only through reconciliation
- Ready becomes in service only through Check-in
- In-service becomes completed after expiration
- Invalid transitions are rejected

### Timing

- Duration equals party size multiplied by three seconds
- Check-in sets consistent timestamps
- Completion occurs at or after `completes_at`

### Capacity

- Ready parties consume no seats
- Completed parties consume no seats
- In-service parties consume their party size
- Concurrent Check-ins do not exceed capacity

### Idempotency

- Repeated reconciliation does not alter already-correct state
- Repeated Check-in does not consume seats twice

---

## 19. Decisions intentionally deferred

The following decisions should wait until implementation provides more information:

- Exact service-object folder and naming convention
- Whether to use Rails enums or string-backed statuses
- Exact token format
- Whether domain errors use result objects or exceptions
- Whether reconciliation locks internally or requires the caller to hold the lock
- Exact HTTP status codes for stale state transitions
- Whether status polling runs every one or two seconds

These should be decided deliberately rather than copied from a generic Rails pattern.

---

## 20. Domain-model definition of done

The domain layer is complete when:

- Party states and transitions are explicit
- Queue ordering is deterministic
- Capacity calculations come from authoritative records
- The shared transaction lock is implemented
- Invalid Check-ins are rejected server-side
- Service completion is timestamp-based
- Public tokens work across independent browser sessions
- Concurrency tests prove occupied seats never exceed 10
- Reconciliation is idempotent
