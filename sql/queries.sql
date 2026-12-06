-- ============================================================================
-- PART 5: SQL DATA VERIFICATION (PostgreSQL 19)
-- DB Fiddle Link: https://dbfiddle.uk/bXd5g2Aj
-- Reference Timestamp ("now"): 2026-03-01 00:00
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 5.1 REQUIRED QUERIES
-- ----------------------------------------------------------------------------

-- 1a: Lists every room with its confirmed booking count and total booked value, defaulting empty rooms to 0 (treats 'Confirmed' as 'confirmed' and includes confirmed zero-night rows).
SELECT r.id AS room_id,
       r.room_number,
       r.room_type,
       COUNT(b.id) AS confirmed_bookings,
       COALESCE(SUM(b.totalprice), 0) AS total_booked_value
FROM rooms r
LEFT JOIN bookings b
  ON b.room_id = r.id
 AND LOWER(b.status) = 'confirmed'
GROUP BY r.id, r.room_number, r.room_type
ORDER BY r.id;

-- 1b (Primary): Finds guest IDs with more than one booking in the bookings table using GROUP BY and HAVING.
SELECT guest_id,
       COUNT(*) AS booking_count
FROM bookings
GROUP BY guest_id
HAVING COUNT(*) > 1
ORDER BY booking_count DESC;

-- 1b (Extra - Normalized Email): Combines duplicate guest profiles (Rahul Verma IDs 1 & 4) to show 3 total bookings.
SELECT LOWER(g.email) AS guest_email,
       MIN(g.firstname || ' ' || g.lastname) AS guest_name,
       COUNT(b.id) AS booking_count
FROM guests g
JOIN bookings b ON b.guest_id = g.id
GROUP BY LOWER(g.email)
HAVING COUNT(b.id) > 1
ORDER BY booking_count DESC;

-- 1c: Finds rooms free for every night from 2026-03-12 to the morning of 2026-03-14 (ignoring cancelled bookings and allowing morning checkout on 2026-03-12).
SELECT r.id AS room_id,
       r.room_number,
       r.room_type,
       r.price_per_night
FROM rooms r
WHERE NOT EXISTS (
    SELECT 1
    FROM bookings b
    WHERE b.room_id = r.id
      AND LOWER(b.status) = 'confirmed'
      AND b.checkin < DATE '2026-03-14'
      AND b.checkout > DATE '2026-03-12'
)
ORDER BY r.id;

-- 1d: Calculates valid confirmed nights booked per room in March 2026, clamping stays to March edges and skipping skipping reversed-date and zero-night rows (bookings 3 and 4).
SELECT r.id AS room_id,
       r.room_number,
       r.room_type,
       COALESCE(
           SUM(
               CASE WHEN b.id IS NOT NULL THEN
                   LEAST(b.checkout, DATE '2026-04-01') - GREATEST(b.checkin, DATE '2026-03-01')
               END
           ),
           0
       ) AS march_nights_booked
FROM rooms r
LEFT JOIN bookings b
  ON b.room_id = r.id
 AND LOWER(b.status) = 'confirmed'
 AND b.checkout > b.checkin
 AND b.checkin < DATE '2026-04-01'
 AND b.checkout > DATE '2026-03-01'
GROUP BY r.id, r.room_number, r.room_type
ORDER BY r.id;


-- ----------------------------------------------------------------------------
-- 5.2 DATA AUDIT QUERIES (With Application Bug & Preventive DB Constraint)
-- ----------------------------------------------------------------------------

-- Audit 1: Detects overlapping confirmed bookings on the same room (double-booking on Room 101: bookings 1 and 2).
-- Likely app cause: Missing availability check or two concurrent booking requests processed without locking.
-- Preventive constraint: EXCLUDE USING gist (room_id WITH =, daterange(checkin, checkout) WITH &&) WHERE (LOWER(status) = 'confirmed').
-- Requires the btree_gist extension for GiST equality on room_id.
SELECT b1.id AS booking_1, b2.id AS booking_2, b1.room_id,
       b1.checkin AS b1_checkin, b1.checkout AS b1_checkout,
       b2.checkin AS b2_checkin, b2.checkout AS b2_checkout
FROM bookings b1
JOIN bookings b2 ON b1.room_id = b2.room_id AND b1.id < b2.id
WHERE LOWER(b1.status) = 'confirmed'
  AND LOWER(b2.status) = 'confirmed'
  AND b1.checkin < b2.checkout
  AND b1.checkout > b2.checkin;

-- Audit 2: Detects bookings with reversed dates or zero-night stays (bookings 3 and 4).
-- Likely app cause: Missing date-range validation on the backend API allowing checkout on or before checkin.
-- Preventive constraint: CHECK (checkout > checkin).
SELECT id, room_id, guest_id, checkin, checkout, totalprice, status
FROM bookings
WHERE checkout <= checkin;

-- Audit 3: Detects inconsistent status capitalization ("Confirmed" vs "confirmed").
-- Likely app cause: Status saved as unvalidated free text across different code paths without normalizing case.
-- Preventive constraint: CHECK (status IN ('confirmed', 'cancelled', 'pending')) or an ENUM column type.
SELECT DISTINCT status
FROM bookings;

-- Audit 4: Detects bookings pointing to non-existent rooms or guests (room_id 9 and guest_id 42).
-- Likely app cause: API inserts booking records without checking if the room or guest exists, or parent rows were deleted without cleanup.
-- Preventive constraint: FOREIGN KEY (room_id) REFERENCES rooms(id) and FOREIGN KEY (guest_id) REFERENCES guests(id).
SELECT b.id AS booking_id, b.room_id, b.guest_id
FROM bookings b
LEFT JOIN rooms r ON b.room_id = r.id
LEFT JOIN guests g ON b.guest_id = g.id
WHERE r.id IS NULL OR g.id IS NULL;

-- Audit 5: Detects bookings where totalprice does not equal nights * room price_per_night (booking 8: 21000 vs 19500).
-- Likely app cause: Total price is calculated on the client side and trusted directly by the server instead of recomputing.
-- Preventive constraint: Server-side price calculation or a BEFORE INSERT/UPDATE trigger enforcing totalprice = (checkout - checkin) * price_per_night.
SELECT b.id AS booking_id, b.totalprice,
       (b.checkout - b.checkin) * r.price_per_night AS expected_price
FROM bookings b
JOIN rooms r ON b.room_id = r.id
WHERE b.checkout > b.checkin
  AND b.totalprice <> (b.checkout - b.checkin) * r.price_per_night;

-- Audit 6: Detects duplicate identical payments on the same booking (payments 2 and 3 on booking 2).
-- Likely app cause: User double-clicked pay or payment webhook retried without an idempotency check.
-- Preventive constraint: UNIQUE (booking_id, kind, amount, paid_at) or a unique payment gateway idempotency key.
SELECT booking_id, amount, paid_at, COUNT(*) AS duplicate_count
FROM payments
GROUP BY booking_id, amount, paid_at
HAVING COUNT(*) > 1;

-- Audit 7: Compares total captured payments against booking totalprice (2 and 8 overpaid; 7 and 11 unpaid despite deposit flag; 3, 4, 10 have depositpaid = FALSE).
-- Likely app cause: No upper cap on total payments collected per booking (8 overpaid), and depositpaid set to TRUE before payment succeeded (7, 11).
-- Preventive constraint: Trigger/check capping captured payments at totalprice and deriving depositpaid from captured payments.
SELECT b.id AS booking_id, b.totalprice, b.depositpaid, COALESCE(SUM(p.amount), 0) AS total_captured
FROM bookings b
LEFT JOIN payments p ON p.booking_id = b.id AND p.status = 'captured'
GROUP BY b.id, b.totalprice, b.depositpaid
HAVING COALESCE(SUM(p.amount), 0) <> b.totalprice;

-- Audit 8: Detects orphan payments, captured payments on cancelled bookings, and failed payments (payments 6, 7, 8).
-- Likely app cause: Cancellation flow changes status without issuing a refund (payment 6), and payments table lacks a foreign key check (payment 7).
-- Preventive constraint: FOREIGN KEY (booking_id) REFERENCES bookings(id) and transactional refund rule when booking status becomes cancelled.
SELECT p.id AS payment_id, p.booking_id, p.amount, p.status AS payment_status, b.status AS booking_status
FROM payments p
LEFT JOIN bookings b ON p.booking_id = b.id
WHERE b.id IS NULL OR LOWER(b.status) = 'cancelled' OR p.status = 'failed';

-- Audit 9: Detects bookings marked depositpaid = TRUE with no captured payment (bookings 7 and 11).
-- Likely app cause: Application sets depositpaid = TRUE optimistically before confirming the payment gateway capture succeeded.
-- Preventive constraint: Trigger updating depositpaid strictly from verified 'captured' rows in payments.
SELECT b.id AS booking_id, b.depositpaid, p.id AS payment_id
FROM bookings b
LEFT JOIN payments p ON p.booking_id = b.id AND p.status = 'captured'
WHERE b.depositpaid = TRUE AND p.id IS NULL;

-- Audit 10: Detects messages referencing non-existent guests (message 3 -> guest_id 99).
-- Likely app cause: Message submission endpoint accepts arbitrary guest_id values without verifying the guest record exists.
-- Preventive constraint: FOREIGN KEY (guest_id) REFERENCES guests(id).
SELECT m.id AS message_id, m.guest_id, m.subject
FROM messages m
LEFT JOIN guests g ON m.guest_id = g.id
WHERE g.id IS NULL;

-- Audit 11: Detects malformed emails, missing phone numbers, and case-insensitive duplicate guest accounts (guests 1, 3, 4, 5).
-- Likely app cause: Email lookup is case-sensitive (creating duplicate Rahul profiles), email format is unvalidated (Fatima), and phone is left optional (Arjun).
-- Preventive constraint: CREATE UNIQUE INDEX idx_guests_email_lower ON guests (LOWER(email)), CHECK (email ~* '^[^@]+@[^@]+\.[^@]+$'), and phone TEXT NOT NULL.
SELECT id, firstname, lastname, email, phone
FROM guests
WHERE email !~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'
   OR phone IS NULL
   OR LOWER(email) IN (
       SELECT LOWER(email) FROM guests GROUP BY LOWER(email) HAVING COUNT(*) > 1
   );

-- Audit 12: Detects duplicate room numbers and missing/zero nightly rates (rooms 1, 5, 6, 7).
-- Likely app cause: Admin room-creation form lacks a uniqueness check on room_number and allows saving empty or 0 prices.
-- Preventive constraint: UNIQUE (room_number) and price_per_night INT NOT NULL CHECK (price_per_night > 0).
SELECT *
FROM rooms
WHERE price_per_night IS NULL
   OR price_per_night <= 0
   OR room_number IN (
       SELECT room_number FROM rooms GROUP BY room_number HAVING COUNT(*) > 1
   );

-- Audit 13: Detects impossible timestamps where booking was created after check-in (booking 5) or before guest existed (booking 9).
-- Likely app cause: Booking timestamps or dates are trusted from the client or backfilled without checking server clock or guest creation date.
-- Preventive constraint: Server-generated DEFAULT CURRENT_TIMESTAMP for created_at and CHECK (created_at::date <= checkin).
SELECT b.id AS booking_id, b.created_at AS booking_created, b.checkin,
g.id AS guest_id, g.created_at AS guest_created
FROM bookings b
LEFT JOIN guests g ON b.guest_id = g.id
WHERE b.created_at::date > b.checkin
OR b.created_at::date < g.created_at;

-- 5.3 FROM DATA TO API (Comparing SQL Bugs Against Restful-Booker API)

-- Note: Overlapping room bookings and orphan room references cannot be tested against
-- the Restful-Booker API because its schema has no rooms table or room_id field.


-- Problem 1: Reversed dates (checkout < checkin, matching SQL bookings.id = 3)
-- Request (Postman Request 14): POST https://restful-booker.herokuapp.com/booking
-- Body: {"firstname":"Qa","lastname":"Reversed","totalprice":111,"depositpaid":true,"bookingdates":{"checkin":"2026-12-11","checkout":"2026-12-07"},"additionalneeds":"Breakfast"}
-- Response: 200 OK -> API accepted and persisted the reversed-date booking (verified via GET /booking/{{reversedId}}).

-- Problem 2: Zero-night stay (checkin = checkout, matching SQL bookings.id = 4)
-- Request (Postman Request 16): POST https://restful-booker.herokuapp.com/booking
-- Body: {"firstname":"Qa","lastname":"ZeroNight","totalprice":3800,"depositpaid":false,"bookingdates":{"checkin":"2026-12-20","checkout":"2026-12-20"},"additionalneeds":"None"}
-- Response: 200 OK -> {"bookingid":1116,"booking":{"firstname":"Qa","lastname":"ZeroNight","totalprice":3800,"depositpaid":false,"bookingdates":{"checkin":"2026-12-20","checkout":"2026-12-20"},"additionalneeds":"None"}}

-- 5.4 DEVELOPER BUG REPORT (Most Serious Data Problem)
-- Title: [BUG-DATA-01] Double-booking allowed: two confirmed, deposit-paid stays overlap on Room 101 (room_id = 1)
-- Environment: PostgreSQL 19 (dbfiddle.uk), bookings & rooms tables (snapshot as of 2026-03-01 00:00)
-- Severity / Priority: Critical / P0 (causes immediate guest displacement on arrival, forced refunds, and reputation loss)
-- Context: The public website rejects overlapping room bookings with 409 Conflict, yet the database still contains
--          an overlapping confirmed pair—suggesting the backend lacks a database-level exclusion constraint against race conditions.
-- Query Evidence (Audit 1):
--   SELECT b1.id AS booking_1, b2.id AS booking_2, b1.room_id,
--          b1.checkin AS b1_checkin, b1.checkout AS b1_checkout,
--          b2.checkin AS b2_checkin, b2.checkout AS b2_checkout
--   FROM bookings b1
--   JOIN bookings b2 ON b1.room_id = b2.room_id AND b1.id < b2.id
--   WHERE LOWER(b1.status) = 'confirmed' AND LOWER(b2.status) = 'confirmed'
--     AND b1.checkin < b2.checkout AND b1.checkout > b2.checkin;
-- Query Output:
--   booking_1: 1 | booking_2: 2 | room_id: 1 | b1_checkin: 2026-03-10 | b1_checkout: 2026-03-14 | b2_checkin: 2026-03-12 | b2_checkout: 2026-03-15
-- Expected Result: Only one confirmed booking may exist per physical room for overlapping nights; the second booking should be blocked.
-- Fix: Add transactional locking during checkout plus a PostgreSQL exclusion constraint:
--      EXCLUDE USING gist (room_id WITH =, daterange(checkin, checkout) WITH &&) WHERE (LOWER(status) = 'confirmed');
