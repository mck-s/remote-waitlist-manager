# Remote Waitlist Manager — Assignment Analysis

## 1. Purpose

Build a browser-based waitlist application for a restaurant.

A diner must be able to:

1. Join the restaurant waitlist.
2. View the current state of their party.
3. Check in when the system says seats are available.
4. Continue viewing the same party state across browser sessions.
5. See when their service is complete.

The application must be runnable locally with:

```bash
docker compose up
```

---

## 2. Required technology constraints

### Frontend rendering pattern

The application must use one of:

- Isomorphic server-side rendering
- Pure server-side rendering
- Islands architecture

A single-page application is not allowed.

### Frontend technology

The application must use one of:

- Vanilla JavaScript with no dependencies
- React
- HTMX

### Backend technology

The application must use one of:

- Ruby on Rails
- Node.js, Deno, or Bun with a backend framework

Next.js and NestJS are not allowed.

### Database

The application must use one of:

- PostgreSQL
- MySQL
- MongoDB
- Redis

### Selected stack

This implementation will use:

- Ruby on Rails
- Server-rendered ERB templates
- HTMX for polling and partial-page updates
- PostgreSQL
- Docker Compose

---

## 3. Explicit business requirements

### Restaurant capacity

The restaurant has a fixed capacity of 10 seats.

The system must never allow more than 10 seats to be occupied at one time.

```text
occupied seats <= 10
```

### Service duration

Service duration is fixed at three seconds per person.

```text
service duration = party size × 3 seconds
```

Examples:

| Party size | Service duration |
| ---------: | ---------------: |
|          1 |        3 seconds |
|          2 |        6 seconds |
|          4 |       12 seconds |
|         10 |       30 seconds |

### Joining the waitlist

The initial page must contain a form with:

- Name
- Party size
- Submit button

When submitted successfully, a new party is added to the waitlist.

### Checking party status

After joining, the diner must be able to view the current state of their party.

The party state must be stored on the server and persisted in the database.

It must not exist only in browser memory.

### Cross-session access

The user must be able to view the same queued party across multiple browser sessions.

The implementation will provide an unguessable public party URL, such as:

```text
/parties/:public_token
```

A browser cookie may be used for convenience, but it must not be the only way to access the party.

### Becoming ready

When enough seats are available for the first queued party, that party becomes ready.

The party's page must then display a Check-in button.

### Checking in

When the diner clicks Check-in:

1. The party is removed from the waiting queue.
2. The party enters service.
3. Occupied seats increase by the party size.
4. Service timing begins.
5. The system records when service will complete.

A party must not be able to check in:

- Before becoming ready
- More than once
- When doing so would exceed restaurant capacity

### Completing service

When the service completion time is reached:

1. The party becomes completed.
2. Its seats become available again.
3. The system evaluates the next party in the queue.
4. If that party fits, it becomes ready.
5. If that party does not fit, the queue waits until more seats are available.

---

## 4. Proposed party lifecycle

```text
waiting
  ↓
ready
  ↓
in_service
  ↓
completed
```

### Waiting

The party has joined the queue but cannot check in yet.

### Ready

The party is first in line and enough seats are available.

The Check-in button is visible.

### In service

The party has checked in and currently occupies seats.

### Completed

The calculated service duration has elapsed and the party no longer occupies seats.

---

## 5. Core invariants

These conditions must always remain true.

### Capacity invariant

```text
sum of party sizes currently in service <= 10
```

This must remain true even when multiple users submit requests concurrently.

### Server-authoritative state

The database is the source of truth for:

- Queue order
- Party state
- Check-in eligibility
- Occupied seats
- Service completion

The browser must not independently decide that a party is ready or completed.

### Valid transition invariant

Only these transitions are allowed:

```text
waiting → ready
ready → in_service
in_service → completed
```

The application must reject invalid transitions such as:

```text
waiting → in_service
completed → in_service
ready → completed
```

### Single check-in invariant

A party may enter service only once.

Repeated or concurrent Check-in requests must not create duplicate service state or consume seats twice.

### Queue-order invariant

Only the first waiting party is evaluated for readiness.

A later, smaller party must not skip ahead simply because it fits the currently available seats.

### Timing invariant

Service completion must be determined from server timestamps, not from a browser countdown.

The browser countdown is only a display of server-authoritative timing.

---

## 6. Requirement interpretations

### Strict FIFO behavior

The assignment says the system should check the next party and wait if that party does not fit.

This implementation interprets that as strict first-in, first-out behavior.

Example:

```text
Available seats: 3

Queue:
1. Party A — 4 people
2. Party B — 2 people
```

Party B does not become ready.

The system waits until at least four seats are available for Party A.

### Ready parties do not occupy seats

A party consumes seats only after successfully checking in.

A party in the ready state reserves its place in the queue but does not yet occupy restaurant capacity.

### Party size validation

A party size must be between 1 and 10.

A party larger than 10 can never fit within the restaurant and must be rejected when joining.

### One restaurant

The assignment describes a single restaurant with a hardcoded capacity.

The initial implementation will model only one restaurant or one global waitlist.

Multi-restaurant support is outside the assignment scope.

### Completion processing

Service completion may be reconciled during relevant incoming requests, including status polling.

A background job system is not initially required.

This decision may be revisited if request-driven reconciliation creates correctness problems.

---

## 7. Open questions and documented assumptions

### Can a party cancel?

The assignment does not mention cancellation.

Assumption:

- Cancellation will not be implemented unless needed after the core requirements are complete.

### Can a diner change their name or party size?

The assignment does not require editing.

Assumption:

- Party details cannot be changed after joining.

### What happens if a ready party never checks in?

The assignment does not define a timeout.

Assumption:

- The party remains ready indefinitely.
- Later parties do not skip it.

### Should queue position be displayed?

The assignment requires status visibility but does not explicitly require a numbered position.

Possible enhancement:

- Display the number of parties ahead.
- Avoid promising an exact wait time unless it can be calculated reliably.

### Should completed parties remain accessible?

Assumption:

- The durable party URL continues to display a completed state.
- Completed records are not immediately deleted.

### Is authentication required?

The assignment does not mention user accounts or staff authentication.

Assumption:

- No login or account system will be implemented.
- Access to a party is controlled through an unguessable public token.

---

## 8. Initial acceptance criteria

### Joining

- A diner can submit a valid name and party size.
- A valid submission creates one persisted party.
- An invalid name shows a useful validation error.
- A party size below 1 is rejected.
- A party size above 10 is rejected.
- Duplicate form submission does not unintentionally create multiple parties.

### Status access

- After joining, the diner is redirected to a durable party URL.
- The same URL can be opened in another browser session.
- An unknown token displays a safe not-found state.
- Refreshing the page does not lose party state.

### Queue behavior

- Parties are ordered deterministically.
- Only the first waiting party can become ready.
- A later party cannot skip a larger first party.
- A party becomes ready when enough seats are available.

### Check-in

- Only a ready party sees an enabled Check-in action.
- The server rejects check-in for a waiting party.
- The server rejects repeated check-in.
- Concurrent check-ins cannot exceed capacity.
- Successful check-in records the start and completion timestamps.

### Completion

- A party completes after three seconds per person.
- Completed parties no longer consume capacity.
- Completion can cause the next party to become ready.
- Repeated reconciliation does not corrupt party state.

### User experience

- The join form is usable on a mobile-sized screen.
- Waiting, ready, in-service, and completed states are visually distinct.
- The ready state makes the Check-in action obvious.
- Loading and error states are understandable.
- The application does not require a manual page refresh to observe normal state changes.

### Packaging

- A new reviewer can start the application with `docker compose up`.
- PostgreSQL starts through Docker Compose.
- Setup instructions are complete.
- Tests can be run through a documented command.
- No machine-specific configuration is committed.

---

## 9. Out of scope for the initial implementation

Unless required later, the following are out of scope:

- Multiple restaurants
- Staff administration interface
- User accounts
- SMS or email notifications
- Party cancellation
- Editing joined parties
- Reservations
- Table-level seating
- Analytics
- Queue optimization that skips parties
- WebSockets
- Redis
- Sidekiq
- Production deployment infrastructure

---

## 10. Evaluation priorities

The assignment lists evaluation criteria in this order:

1. Customer focus
2. Functionality
3. Code quality
4. Architecture
5. Quality assurance

This means the implementation should prioritize:

- A clear and intuitive diner journey
- Correct queue and capacity behavior
- Maintainable code with clear responsibilities
- Architecture appropriate to the assignment's size
- Tests focused on business risk, especially concurrency
