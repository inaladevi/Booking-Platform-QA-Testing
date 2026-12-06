# Bug reports

**Environment (web bugs):** Google Chrome 158.0.8127.108 (arm64), macOS Sequoia 15.7.3, MacBook Air 13-inch (M4), site https://automationintesting.online, tested Sun 6 Dec 2026 IST.

**Environment (API bugs):** Postman desktop app, https://restful-booker.herokuapp.com, macOS Sequoia 15.7.3, Sun 6 Dec 2026 IST.

**Environment (data bug):** PostgreSQL on dbfiddle.uk (https://dbfiddle.uk/bXd5g2Aj), snapshot "now" = 2026-03-01 00:00.

All test data is made up. Where the expected result is my own reasoning and not a quote from a document, the line says "assumption".

---

## BUG-API-01: Login with a wrong password returns 200 instead of 401
**Kind:** API
**Steps:** 1) POST /auth with body `{"username":"admin","password":"wrongpassword"}` (Postman request 12).
**Actual:** 200 OK, body says "Bad credentials". No token.
**Expected:** 401 Unauthorized. Source: HTTP standard (RFC 9110), a failed login is an authentication failure. The API docs do not list a failed-login response (assumption).
**Severity:** Medium. Clients that only check the status code will think the login worked.
**Priority:** Medium.
**Evidence:** api-15, api-19 (my test expecting 401 fails)

## BUG-API-02: API accepts and stores a booking where check-out is before check-in
**Kind:** API
**Steps:** 1) POST /booking with checkin 2026-12-11 and checkout 2026-12-07 (request 14). 2) GET /booking/{id} (request 15).
**Actual:** 200 OK on create. GET returns the booking with the reversed dates.
**Expected:** 400 and nothing saved. Source: a stay cannot end before it starts (assumption, the docs do not say).
**Severity:** Medium. Bad data is stored (same problem as bookings 3 and 4 in my SQL audit).
**Priority:** Medium.
**Evidence:** api-16, api-17, api-18

## BUG-API-03: DELETE booking returns 201 Created
**Kind:** API / docs mismatch
**Steps:** 1) DELETE /booking/{id} with a valid token (request 9).
**Actual:** 201 Created, body "Created". The booking is gone afterwards (GET returns 404, api-14).
**Expected:** 200 or 204. The docs table says 200 but the docs example shows 201, so the docs contradict themselves. 201 means something was created.
**Severity:** Low.
**Priority:** Low.
**Evidence:** api-11, api-13, api-14

## BUG-WEB-01: Booking an already-booked room crashes the page
**Kind:** Website, non-obvious (depends on existing data)
**Steps:**
1. Home page: Check In 10/12/2026, Check Out 12/12/2026, press Check Availability.
2. Open Suite Room (room 3, £225 per night). URL: /reservation/3?checkin=2026-12-10&checkout=2026-12-12. Price summary shows £490.
3. Press Reserve Now, fill in made-up guest details and submit. The page shows "Booking Confirmed 2026-12-10 - 2026-12-12".
4. Try to book the same room and the same dates again.

**Actual:** The booking request returns 409 (DevTools Network, 320 ms). The page is replaced by "This page couldn't load" with Reload and Back buttons. The console shows a TypeError reading 'length'. The Network log also shows a 400 on a booking request (cause not checked).
Earlier run (different room, 19-21 Dec over an existing 18-20 Dec booking) gave the same crash and a response body of `{"error":"Failed to create booking"}`.
**Expected:** A readable message such as "These dates are not available", and the form stays usable. Source: the site already refuses the overlap (409), so a normal message is the expected behaviour (assumption).
**Also checked:** adjacent dates (20-22 over 18-20) return 201, which is correct.
**Severity:** Major. The guest sees a crash instead of an explanation.
**Priority:** High.
**Evidence:** web-21 (home page dates), web-22 (price summary £490), web-23 (Booking Confirmed), web-25 (crash page, Network 400 and 409), web-09, web-10, web-13

## BUG-WEB-02: Home page form accepts check-in after check-out, giving negative nights and a £-560 total
**Kind:** Website
**Steps:**
1. Open the home page.
2. Enter Check In 11/12/2026 and Check Out 07/12/2026, press Check Availability.
3. Open the room (£150 per night). URL contains checkin=2026-12-11&checkout=2026-12-07. Look at the price summary. *(Check these against web-14 and web-15 and correct if different.)*

**Actual:** The dates are accepted. The summary shows £150 × -4 nights, plus £25 cleaning and £15 service, total £-560. Reserve Now is enabled.
**Expected:** An error message, and Reserve Now disabled. Source: a stay cannot end before it starts (assumption).
**Severity:** Major. A booking with a negative total would corrupt the owner's records.
**Priority:** High.
**Evidence:** web-14, web-15, web-16

## BUG-WEB-03: Reserve Now stays enabled for dates the calendar marks Unavailable
**Kind:** Website, non-obvious (depends on existing bookings)
**Steps:**
1. After booking Suite Room for 10-12 Dec 2026 (see BUG-WEB-01), go to the home page, enter the same dates and press Check Availability.
2. Open Suite Room for those dates.

**Actual:** The calendar shows "Unavailable" on the booked days, but the same days are still "Selected" on top of it. The price summary shows £490 and Reserve Now is enabled.
**Expected:** Booked dates cannot be selected, or Reserve Now is disabled with a message. Source: common sense and the site's own "Unavailable" label (assumption).
**Severity:** Medium.
**Priority:** Medium.
**Evidence:** web-24 (Selected over Unavailable, Reserve Now enabled), web-22 (price summary £490), web-08

## BUG-UX-01: Booking form errors are vague and repeated
**Kind:** UX
**Steps:**
1. Open a room page with dates chosen.
2. Press Reserve Now with the fields empty.

**Actual:** Several messages appear (I counted 7). Few say which field is wrong and some are repeated. The wording is technical, for example "size must be between 11 and 21".
**Expected:** One clear message per field, next to the field. Source: usability heuristic "help users recognise and fix errors" (Nielsen).
**Severity:** Low.
**Priority:** Medium.
**Evidence:** web-18

## BUG-DATA-01: Double booking in the data (room_id 1)
**Kind:** Data
**Steps:** 1) Run Audit 1 in sql/queries.sql on dbfiddle.
**Actual:** Bookings 1 (10-14 Mar) and 2 (12-15 Mar) are both confirmed for room_id 1. The nights of 12 and 13 Mar overlap.
**Expected:** One confirmed booking per room per night. Source: business rule (assumption). The website itself returns 409 for overlaps.
**Severity:** Critical (two guests, one room).
**Priority:** High. Fix the data, then add an exclusion constraint (needs the btree_gist extension).
**Evidence:** sql-01 (Audit 1 output)