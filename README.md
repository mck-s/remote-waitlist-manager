# TableCheck SWE Fullstack Take-Home Assignment

Remote Waitlist Manager is a full-stack application designed to handle the waitlist of your restaurant. It manages seating, queueing, and notifications for your diners. **Multiple parties** should be able to join your restaurant's waitlist **concurrently**. Instead of waiting in line to write your name on a piece of paper, you can now join the waitlist virtually and get notified when your table is ready. This will increase your restaurant's efficiency and provide a better experience for your customers.

The user flow is as follows:

- A party of diners go to their favorite restaurant. It's fully booked, but the restaurant gives the option to join a virtual waitlist accessible via browser.
- When the diner opens the app they're asked to input their name and party size.
- After joining the waitlist, they can check the app to verify if it's their turn.
- When the table is ready for them, they check-in via the app and get seated.

## Tech Stack

- Ruby 3.4
- Rails 8
- PostgreSQL
- HTMX
- Minitest

## Running the Application

Install dependencies

```bash
bundle install
```

Create the database

```bash
bin/rails db:create
bin/rails db:migrate
```

Start the Rails server

```bash
bin/dev
```

or

```bash
bin/rails server
```

Open

```
http://localhost:3000
```

## Running Tests

Run all tests

```bash
bin/rails test
```

Run system tests

```bash
bin/rails test:system
```

Run request tests

```bash
bin/rails test test/requests
```

Run service tests

```bash
bin/rails test test/services
```

## Architecture

Business logic is separated from controllers using service objects.

```
Browser
        │
        ▼
Controller
        │
        ▼
Service Object
        │
        ▼
Model
        │
        ▼
PostgreSQL
```

### Service Objects

| Service           | Responsibility                                   |
| ----------------- | ------------------------------------------------ |
| JoinWaitlist      | Creates a new waiting party                      |
| ReconcileWaitlist | Determines which waiting parties become ready    |
| CheckInParty      | Checks in a ready party and schedules completion |

Controllers remain thin and primarily coordinate HTTP requests and responses.

## Waitlist Flow

```
Join Waitlist
      │
      ▼
Waiting
      │
      ▼
ReconcileWaitlist
      │
      ▼
Ready
      │
      ▼
Customer Check-in
      │
      ▼
In Service
      │
      ▼
Automatic Completion
      │
      ▼
Completed
```

Status updates are performed using HTMX polling every two seconds while the party is active. Polling automatically stops once the visit is completed.

## Design Decisions

### Server-rendered UI

The application uses Rails views with HTMX instead of a client-side SPA.

This keeps the application simple while still providing live updates without full page refreshes.

### Public Tokens

Customers access their waitlist using randomly generated public tokens rather than sequential database IDs to prevent enumeration.

## Business Requirements

**Restaurant Capacity**

Hardcoded to 10 seats.

**Service Time Calculation**

Hardcoded to 3 seconds per person. Example: A party of 4 takes 12 seconds to complete the service.

**Joining the waitlist**

The diner opens the app that shows a single form with these form elements:

1. Name input (text)
2. Party size input (number)
3. Submit button. When clicked, the party is added to the waitlist queue.

**Checking in and starting the service**

When the queued party is ready to begin service, the app should display a "check in" button. When clicked:

- The party is removed from the waitlist queue.
- The number of seats available should be decreased by the party size.
- The service countdown starts for that party.

Importantly, the user _must_ be able to view the state of their queued party across multiple browser sessions.

**Queue management**

When a party completes service:

- The system checks the queue for the next party.
- If the seats available are enough for the next party size, the next party’s app shows a new “Check-in” button.
- If not, wait until enough seats are available.

## Author

McK Schroeder
