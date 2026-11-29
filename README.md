# ReShare: Food Redistribution System

ReShare is a web application that connects organizations with surplus food (bakeries, restaurants, supermarkets) to community kitchens and shelters that can use it, with volunteers handling the pickup and delivery. A donor lists food, a verified recipient reserves a quantity, a coordinator assigns a volunteer, and the volunteer collects the food and records the delivery. Food that passes its expiry time is expired automatically by the database.

This is a semester project for **Database System**, BS Software Engineering, Riphah International University, Islamabad.

**Team**

| Name |
|---|
| Mamoona Jamil |
| Bisma Yasir |
| Aroosa Feroz |

## Contents

- [Tech stack](#tech-stack)
- [Features by role](#features-by-role)
- [Database design](#database-design)
- [Database concepts demonstrated](#database-concepts-demonstrated)
- [How the system fits together](#how-the-system-fits-together)
- [Setup and run](#setup-and-run)
- [Demo accounts and walkthrough](#demo-accounts-and-walkthrough)
- [Project structure](#project-structure)
- [API overview](#api-overview)
- [Known limitations](#known-limitations)

## Tech stack

| Layer | Technology |
|---|---|
| Database | MySQL 8.0.16 or newer (CHECK constraints are enforced from this version) |
| Backend | Java 17, Spring Boot 3.5, Spring JDBC (`JdbcTemplate`), HikariCP connection pool |
| Security | BCrypt password hashing (`spring-security-crypto`), server-side sessions, role checks |
| Frontend | A single HTML page with plain CSS and JavaScript (no framework) |
| Build | Maven |

## Features by role

**Donor.** Lists surplus food with a category, quantity, unit and expiry time. Sees their own listings, how much of each is reserved, and the reservations made on them.

**Recipient.** Browses food that is currently available, reserves a quantity, tracks reservations through to delivery, and can cancel a reservation. A new recipient organization starts as *Pending* and cannot reserve until a coordinator verifies it.

**Coordinator.** Sees all donations and reservations, assigns an available volunteer and a pickup time to each confirmed reservation, verifies or rejects recipient organizations, monitors volunteer workload, and views reports. Can also cancel reservations.

**Volunteer.** Sees assigned pickups, marks food as picked up, and records the delivery outcome (*Delivered*, *Partial* or *Failed*) with the quantity delivered.

**Administrator.** Creates coordinator accounts, suspends or reactivates users, manages food categories (a category in use cannot be deleted), and views reports.

Donors, recipients and volunteers can sign up from the home page. Coordinator and administrator accounts are created by an administrator.

## Database design

The schema has 11 tables. Reservations sit between donations and recipients, which resolves the many-to-many relationship between them.

```mermaid
erDiagram
    Roles ||--o{ Users : "has"
    Organizations |o--o{ Users : "employs"
    Organizations ||--o| Recipient_Profiles : "has"
    Organizations ||--o{ Donations : "offers"
    Food_Categories ||--o{ Donations : "classifies"
    Donations ||--o{ Reservations : "is reserved by"
    Recipient_Profiles ||--o{ Reservations : "makes"
    Users ||--o| Volunteers : "is"
    Reservations ||--o| Pickup_Assignments : "has"
    Volunteers ||--o{ Pickup_Assignments : "performs"
    Pickup_Assignments ||--o| Deliveries : "results in"
    Reservations ||--o{ Feedback : "reviewed in"
    Organizations ||--o{ Feedback : "receives"
```

### Constraints

| Type | Where it is used |
|---|---|
| Primary key | Every table, with `AUTO_INCREMENT` integer IDs |
| Foreign key | 13 relationships, so a reservation cannot point to a missing donation, and a parent row cannot be deleted while children reference it |
| NOT NULL | All required columns. `Users.Organization_ID` is nullable on purpose, because admins, coordinators and volunteers have no organization |
| UNIQUE | Email, role name, category name; one recipient profile per organization; one volunteer record per user; **one pickup per reservation**; **one delivery per pickup**; one review per reservation and organization |
| CHECK | Donation quantity > 0, expiry after listing time, requested quantity > 0, delivered quantity >= 0, rating between 1 and 5 |
| ENUM | Donation, reservation, pickup and delivery statuses, verification status, volunteer availability, organization type |
| DEFAULT | Initial statuses, `Is_active = TRUE`, creation timestamps |

### Views

- `v_Donation_Details` joins donations with their organization and category and calculates reserved and remaining quantity. Remaining quantity is never stored, which keeps the schema in third normal form and avoids values going out of sync.
- `v_Reservation_Details` joins a reservation with its donor, recipient, volunteer, pickup and delivery in one row, using `LEFT JOIN` so reservations without a pickup yet still appear.

### Trigger

`trg_No_Expired_Reservation` runs before every insert into `Reservations` and rejects the row if the donation has expired, even if the insert bypasses the stored procedures.

### Stored procedures and event

| Procedure | Purpose |
|---|---|
| `sp_Reserve_Donation` | Checks the donation is available, the recipient is verified and the quantity fits, then creates a confirmed reservation |
| `sp_Cancel_Reservation` | Cancels a pending or confirmed reservation, fails its unstarted pickup, and frees the volunteer |
| `sp_Assign_Volunteer` | Assigns an available volunteer to a confirmed reservation and marks them busy |
| `sp_Mark_Picked_Up` | Moves the pickup to *Picked_Up* and the reservation to *Collected* |
| `sp_Record_Delivery` | Validates that the outcome matches the quantity, records the delivery, and closes the pickup and reservation |
| `sp_Update_Donation_Quantity` | Changes a donation quantity, never below what is already reserved |
| `sp_Set_User_Active` | Suspends or reactivates a user and keeps volunteer availability consistent |
| `sp_Refresh_Donation_Status` | Recalculates a donation's status (available, partially reserved, reserved, collected, delivered) from its reservations |
| `sp_Expire_Donations` | Expires overdue food, cancels its open reservations, and frees volunteers |

`ev_Expire_Donations` is a scheduled event that runs `sp_Expire_Donations` every hour.

The `sql/` folder also contains 11 report queries (food available now, donations by category and status, items expiring within 48 hours, volunteer ranking, food delivered per recipient and per month, average rating per donor, and more) and, at the end of the main script, a commented block of statements that are expected to fail, which demonstrates each constraint.

## Database concepts demonstrated

| Concept | How it appears in the project |
|---|---|
| Normalization (3NF) | Derived values such as remaining quantity are calculated in a view; lookup data lives in separate tables |
| Entity-relationship modelling | One-to-many, one-to-one (UNIQUE foreign keys) and many-to-many through `Reservations` |
| Data integrity | Entity, referential and domain integrity through keys, CHECK, ENUM, NOT NULL and DEFAULT |
| Transactions (ACID) | Each procedure is one transaction with an exit handler that rolls back and re-raises on any error |
| Concurrency control | `SELECT ... FOR UPDATE` locks the donation row, so two recipients cannot reserve the same last portion of food |
| Deadlock avoidance | Every procedure locks rows in the same order: donation, reservation, pickup, volunteer |
| Isolation levels | `READ COMMITTED` is set in each procedure to reduce lock contention |
| Triggers | Blocks reservations on expired donations at the table level |
| Scheduled events | Hourly automatic expiry of overdue food |
| Views | Reusable joined and calculated data for the application and reports |
| Joins and subqueries | Inner joins, `LEFT JOIN`, correlated `NOT EXISTS`, aggregates with `GROUP BY` |
| State machines | Status columns move through allowed steps only, and each procedure checks the current state first |
| Indexing | Composite indexes on the columns used by the availability and expiry filters (in `sql/patch.sql`) |
| Secure credential storage | Only BCrypt hashes are stored; users are deactivated rather than deleted |

## How the system fits together

```
Browser (index.html)  <--JSON over HTTP-->  Spring Boot API  <--JDBC-->  MySQL
```

- The page calls `/api/...` endpoints with `fetch`. The Spring Boot application serves that same page, so there is no cross-origin setup.
- Controllers (`AuthController`, `FoodController`, `OpsController`) validate input and check the user's role and ownership. Reads use views and plain SQL; every change that spans several tables calls a stored procedure.
- User IDs always come from the server-side session, never from the request body.
- A procedure error (`SIGNAL SQLSTATE '45000'`) is returned to the page as an HTTP 400 with the procedure's message, which is shown to the user.
- Stored procedures manage their own transactions, so they are never called from inside a Spring `@Transactional` block.
- Dates are handled in the Asia/Karachi time zone across the JVM, the JDBC connection and the JSON output.

## Setup and run

### Prerequisites

- MySQL 8.0.16 or newer, with the event scheduler enabled (it is on by default in MySQL 8)
- Java 17 or newer
- Maven 3.6 or newer

### 1. Create the database

Run the two scripts in this order, using MySQL Workbench or the `mysql` command line:

```
mysql -u root -p < sql/FOOD_REDISTRIBUTION_SYSTEM.sql
mysql -u root -p < sql/patch.sql
```

The first script creates the `Foodredistribution_system` database, the tables, sample data, views, trigger, procedures and event. The second (run it **once**) adds the indexes and updates two procedures. If you need to start over, run `DROP DATABASE IF EXISTS Foodredistribution_system;` and repeat both steps.

If the hourly expiry event does not run, enable the scheduler with `SET GLOBAL event_scheduler = ON;`.

### 2. Set your MySQL login

The application reads the database user and password from environment variables. Set them in the same terminal you will start the app from.

Windows PowerShell:
```
$env:DB_USER = "root"
$env:DB_PASSWORD = "your_mysql_password"
```

Windows Command Prompt:
```
set DB_USER=root
set DB_PASSWORD=your_mysql_password
```

macOS or Linux:
```
export DB_USER=root
export DB_PASSWORD=your_mysql_password
```

### 3. Start the application

```
mvn spring-boot:run
```

Open <http://localhost:8080>. Maven downloads the dependencies on the first run. After editing any file, stop the server with Ctrl+C and run the command again.

### Troubleshooting

| Problem | Likely cause |
|---|---|
| `Access denied for user` | `DB_USER` or `DB_PASSWORD` is not set in the terminal that runs Maven |
| `Unknown database 'foodredistribution_system'` | The SQL script has not been run yet |
| `Port 8080 was already in use` | Another copy is still running; stop it first |
| Signed out after restarting | Expected. Sessions are held in memory |
| Procedure not found or wrong behaviour on assigning volunteers | `sql/patch.sql` was not run |

## Demo accounts and walkthrough

Every demo account uses the password `pass123`. These accounts exist only in the sample data.

| Role | Email | Notes |
|---|---|---|
| Administrator | `admin@foodshare.pk` | Manages users and categories |
| Donor | `hamza@tehzeeb.pk` | Tehzeeb Bakery |
| Recipient | `amna@hopekitchen.pk` | Hope Kitchen (verified) |
| Recipient | `zainab@oldage.pk` | Baghbaan Old Age Home (pending verification) |
| Coordinator | `bisma@foodshare.pk` | Verifies recipients, assigns volunteers |
| Volunteer | `ali.raza@mail.pk` | Available volunteer |

A good end-to-end demonstration:

1. Sign in as the **donor** and list a new food item with a future expiry time.
2. Sign in as the **pending recipient** (`zainab@oldage.pk`) and try to reserve it. The database rejects it with "Recipient is not verified".
3. Sign in as the **coordinator**, open the Recipients tab, and verify that organization.
4. Sign in as the **verified recipient** and reserve part of the food. Reserving more than what is left is rejected.
5. As the **coordinator**, open Reservations and assign the available volunteer with a pickup time. A pickup time after the food's expiry is rejected.
6. As the **volunteer**, mark the food as picked up, then record the delivery. Choosing *Delivered* with a quantity different from the reservation is rejected.
7. Check the donation's status and the reports as the coordinator or administrator.

## Project structure

```
reshare/
├── README.md
├── pom.xml
├── sql/
│   ├── FOOD_REDISTRIBUTION_SYSTEM.sql   schema, sample data, views, trigger, procedures, event, reports
│   └── patch.sql                        indexes and two updated procedures (run once, after the main script)
└── src/main/
    ├── java/pk/reshare/
    │   ├── ReShareApplication.java      application entry point
    │   ├── AuthController.java          login, signup, logout, current user, home stats
    │   ├── FoodController.java          donations, categories, reservations
    │   ├── OpsController.java           volunteers, pickups, deliveries, recipients, reports, users
    │   ├── Guard.java                   sign-in and role checks
    │   ├── Db.java                      thin wrapper over JdbcTemplate, including procedure calls
    │   ├── ApiErrors.java               converts exceptions into JSON error responses
    │   ├── ApiException.java            error with an HTTP status and a safe message
    │   ├── SessionUser.java             what the server remembers about a signed-in user
    │   ├── Rows.java                    date and time-zone helpers
    │   └── Util.java                    input validation helpers
    └── resources/
        ├── application.properties       database connection and server settings
        └── static/index.html            the frontend
```

## API overview

All endpoints are under `/api` and exchange JSON. Errors are returned as `{"error": "message"}`.

| Area | Endpoints | Allowed roles |
|---|---|---|
| Authentication | `POST /login`, `POST /signup`, `POST /logout`, `GET /me`, `GET /stats` | Public (`/me` needs sign-in) |
| Donations | `GET /donations`, `POST /donations`, `PUT /donations/{id}/quantity` | Donor adds and edits; others read |
| Categories | `GET /categories`; `POST`, `PUT`, `DELETE /categories` | Any user reads; Administrator changes |
| Reservations | `POST /reservations`, `GET /reservations`, `PUT /reservations/{id}/cancel` | Recipient; Coordinator can cancel |
| Pickups | `POST /assignments`, `PUT /assignments/{id}/pickup`, `POST /deliveries` | Coordinator assigns; Volunteer acts on their own pickups |
| Volunteers and recipients | `GET /volunteers`, `GET /volunteers/overview`, `GET /recipients`, `PUT /recipients/{id}/verification` | Coordinator, Administrator |
| Reports | `GET /reports/{by-category, by-status, volunteers, delivered-per-recipient}` | Coordinator, Administrator |
| Users | `GET /users`, `POST /users`, `PUT /users/{id}/status` | Administrator |

<!--
Screenshots (add images to docs/screenshots/ and uncomment):
![Home page](docs/screenshots/home.png)
![Donor dashboard](docs/screenshots/donor.png)
![Coordinator reservations](docs/screenshots/coordinator.png)
-->

## Known limitations

- Sessions are stored in memory, so they are lost when the server restarts.
- Lists return the newest 500 rows.
- There is no HTTPS and no login rate limiting.
- Signing up with an existing organization name joins that organization. A real system would require approval.
- The `Feedback` table exists in the schema and is used by a report, but the application has no screen or endpoint for submitting feedback yet.
- The donor "edit quantity" endpoint exists in the API but is not yet used by the page.

## Academic note

This project was built for coursework. The demo data and accounts are fictional and intended for demonstration only.
