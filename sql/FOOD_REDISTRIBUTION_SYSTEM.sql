--  FOOD REDISTRIBUTION SYSTEM
--  Sections: 1 Tables | 2 Sample data | 3 Views | 4 Trigger and procedures | 5 Reports | 6 Test statements
--  Demo password for every user: pass123

CREATE DATABASE Foodredistribution_system;
USE Foodredistribution_system;

-- 1. TABLES

CREATE TABLE Roles (
  Role_ID    INT AUTO_INCREMENT PRIMARY KEY,
  Role_Name  VARCHAR(50) NOT NULL UNIQUE);

CREATE TABLE Organizations (
  Organization_ID INT AUTO_INCREMENT PRIMARY KEY,
  Organization_Name VARCHAR(100) NOT NULL,
  Organization_type ENUM('Donor','Recipient','Both') NOT NULL,
  Address VARCHAR(250),
  City VARCHAR(80),
  Contact_phone VARCHAR(18),
  Contact_email VARCHAR(80));

CREATE TABLE Food_Categories (
  Category_ID INT AUTO_INCREMENT PRIMARY KEY,
  Category_Name VARCHAR(50) NOT NULL UNIQUE,
  Descriptions VARCHAR(250));

CREATE TABLE Users (
  User_ID INT AUTO_INCREMENT PRIMARY KEY,
  Role_ID INT NOT NULL,
  Organization_ID INT NULL,            -- empty for admins, coordinators and volunteers
  Full_Name VARCHAR(80) NOT NULL,
  Email VARCHAR(100) NOT NULL UNIQUE,
  Password_hash VARCHAR(255) NOT NULL,   -- BCrypt hash, never the real password
  Phone VARCHAR(18),
  Created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  Is_active BOOLEAN NOT NULL DEFAULT TRUE,
  FOREIGN KEY (Role_ID) REFERENCES Roles (Role_ID),
  FOREIGN KEY (Organization_ID) REFERENCES Organizations (Organization_ID));

CREATE TABLE Recipient_Profiles (
  Recipient_ID INT AUTO_INCREMENT PRIMARY KEY,
  Organization_ID INT NOT NULL UNIQUE,
  Verification_Status ENUM('Pending','Verified','Rejected') NOT NULL DEFAULT 'Pending',
  Notes VARCHAR(255),
  FOREIGN KEY (Organization_ID) REFERENCES Organizations (Organization_ID));

CREATE TABLE Donations (
  Donation_ID INT AUTO_INCREMENT PRIMARY KEY,
  Organization_ID INT NOT NULL,
  Category_ID INT NOT NULL,
  Title VARCHAR(150) NOT NULL,
  Descriptions TEXT,
  Quantity DECIMAL(10,2) NOT NULL CHECK (Quantity > 0),
  Unit VARCHAR(30) NOT NULL,
  Listed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  Expiry_at DATETIME NOT NULL,
  Status ENUM('Available','Partially_Reserved','Reserved','Collected', 'Delivered','Expired','Cancelled') NOT NULL DEFAULT 'Available',
  FOREIGN KEY (Organization_ID) REFERENCES Organizations (Organization_ID),
  FOREIGN KEY (Category_ID) REFERENCES Food_Categories (Category_ID),
  CHECK (Expiry_at > Listed_at));

CREATE TABLE Volunteers (
  Volunteer_ID INT AUTO_INCREMENT PRIMARY KEY,
  User_ID INT NOT NULL UNIQUE,
  Availability_Status ENUM('Available','Busy','Inactive') NOT NULL DEFAULT 'Available',
  FOREIGN KEY (User_ID) REFERENCES Users (User_ID));

CREATE TABLE Reservations (
  Reservation_ID INT AUTO_INCREMENT PRIMARY KEY,
  Donation_ID INT NOT NULL,
  Recipient_ID INT NOT NULL,
  Requested_Quantity DECIMAL(10,2) NOT NULL CHECK (Requested_Quantity > 0),
  Reserved_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  Status ENUM('Pending','Confirmed','Collected','Completed','Cancelled') NOT NULL DEFAULT 'Pending',
  FOREIGN KEY (Donation_ID) REFERENCES Donations (Donation_ID),
  FOREIGN KEY (Recipient_ID) REFERENCES Recipient_Profiles (Recipient_ID));

CREATE TABLE Pickup_Assignments (
  Assignment_ID INT AUTO_INCREMENT PRIMARY KEY,
  Reservation_ID INT NOT NULL UNIQUE,   -- one pickup per reservation
  Volunteer_ID INT NOT NULL,
  Scheduled_at DATETIME NOT NULL,
  Status  ENUM('Assigned','Picked_Up','Completed','Failed') NOT NULL DEFAULT 'Assigned',
  FOREIGN KEY (Reservation_ID) REFERENCES Reservations (Reservation_ID),
  FOREIGN KEY (Volunteer_ID) REFERENCES Volunteers (Volunteer_ID));

CREATE TABLE Deliveries (
  Delivery_ID INT AUTO_INCREMENT PRIMARY KEY,
  Assignment_ID INT NOT NULL UNIQUE,   -- one delivery per pickup
  Delivered_at DATETIME NOT NULL,
  Delivered_Quantity DECIMAL(10,2) NOT NULL CHECK (Delivered_Quantity >= 0),
  Outcome ENUM('Delivered','Partial','Failed') NOT NULL,
  Notes VARCHAR(300),
  FOREIGN KEY (Assignment_ID) REFERENCES Pickup_Assignments (Assignment_ID));

CREATE TABLE Feedback (
  Feedback_ID INT AUTO_INCREMENT PRIMARY KEY,
  Reservation_ID INT NOT NULL,
  Organization_ID INT NOT NULL,         -- the organization being reviewed
  Rating INT NOT NULL CHECK (Rating BETWEEN 1 AND 5),
  Comments VARCHAR(500),
  Created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (Reservation_ID, Organization_ID),
  FOREIGN KEY (Reservation_ID) REFERENCES Reservations (Reservation_ID),
  FOREIGN KEY (Organization_ID) REFERENCES Organizations (Organization_ID));

-- 2. SAMPLE DATA
--    IDs are given by the order of the rows (1, 2, 3 ...).
--    NOW() is the current time, DATE_ADD(NOW(), INTERVAL 2 DAY) is two days from now.

INSERT INTO Roles (Role_Name) VALUES
  ('Administrator'), ('Donor'), ('Recipient'), ('Coordinator'), ('Volunteer');

INSERT INTO Organizations (Organization_Name, Organization_type, Address, City, Contact_phone, Contact_email) VALUES
  ('Tehzeeb Bakery','Donor','Bank Road Saddar', 'Rawalpindi', '051-1112233', 'customer.care@tehzeeb.pk'),
  ('Yer Istanbul','Donor','F-8 Markaz','Islamabad','051-8480473', 'contact@yeristanbul.pk'),
  ('Imtiaz Mega Store','Donor','6th Road','Rawalpindi','051-3334455', 'support@imtiaz.pk'),
  ('Hope Kitchen','Recipient','G-9 Sector','Islamabad','051-4445566', 'hello@hopekitchen.pk'),
  ('Dar-ul-Aman','Recipient','Commercial Market', 'Rawalpindi', '051-5556677', 'darulaman@shelter.pk'),
  ('Baghbaan Old Age Home','Recipient', 'Committee Chowk', 'Rawalpindi', '033-5161063', 'baghbaan@oldage.pk');

INSERT INTO Food_Categories (Category_Name, Descriptions) VALUES
  ('Cooked Meals','Prepared food that must be eaten quickly'),
  ('Grains','Rice, flour and dry staples'),
  ('Bakery','Bread, biscuits, cakes'),
  ('Fruits & Vegetables', 'Fresh produce'),
  ('Dairy','Milk, yogurt and cheese'),
  ('Packaged Food','Sealed and shelf-stable items');

-- BCrypt hash of the password pass123, used for every demo user
SET @pass = '$2b$10$dLz6IraMzAIsAeuVjVEszeKgLe7tylQygEsruxu3SQfsu9MsfO93G';
INSERT INTO Users (Role_ID, Organization_ID, Full_Name, Email, Password_hash, Phone) VALUES
  (1, NULL, 'System Admin','admin@foodshare.pk',@pass,'0310-0000000'),
  (2, 1,    'Hamza Sheikh','hamza@tehzeeb.pk',@pass,'0300-1111111'),
  (2, 2,    'Bilal Khan','bilal@yeristanbul.pk',@pass,'0300-2222222'),
  (2, 3,    'Fatima Noor','fatima@imtiaz.pk',@pass,'0300-3333333'),
  (3, 4,    'Amna Khan','amna@hopekitchen.pk',@pass,'0300-4444444'),
  (3, 5,    'Imran Shah','imran@shelter.pk',@pass,'0300-5555555'),
  (3, 6,    'Zainab Ali','zainab@oldage.pk',@pass,'0300-6666666'),
  (4, NULL, 'Bisma Yasir','bisma@foodshare.pk',@pass,'0300-7777777'),
  (5, NULL, 'Ali Raza','ali.raza@mail.pk',@pass,'0300-8888888'),
  (5, NULL, 'Mamoona Jamil','mamoona.jamil@mail.pk',@pass,'0300-9999999'),
  (5, NULL, 'Aroosa Feroz', 'aroosa.feroz@mail.pk',@pass,'0300-1010101');

INSERT INTO Recipient_Profiles (Organization_ID, Verification_Status, Notes) VALUES
  (4, 'Verified', 'Community kitchen, serves about 200 meals daily'),
  (5, 'Verified', 'Shelter for homeless women'),
  (6, 'Pending',  'Documents under review');

INSERT INTO Volunteers (User_ID, Availability_Status) VALUES
  (9,  'Available'),
  (10, 'Busy'),        -- has an open pickup
  (11, 'Inactive');

INSERT INTO Donations (Organization_ID, Category_ID, Title, Descriptions, Quantity, Unit, Listed_at, Expiry_at, Status) VALUES
  (1, 3, 'Bread loaves','Fresh bread from the morning batch', 40, 'Pcs',NOW(), DATE_ADD(NOW(), INTERVAL 2 DAY),'Partially_Reserved'),
  (3, 2, 'Rice bags','5 kg sealed bags',20, 'Bags',NOW(), DATE_ADD(NOW(), INTERVAL 60 DAY),'Reserved'),
  (2, 1, 'Biryani trays','Catering surplus, keep warm', 15, 'Trays', NOW(), DATE_ADD(NOW(), INTERVAL 1 DAY),'Available'),
  (3, 4, 'Fresh vegetables', 'Mixed seasonal vegetables',50, 'Kg',NOW(), DATE_ADD(NOW(), INTERVAL 5 DAY),'Available'),
  (3, 5, 'Milk cartons','1 litre sealed cartons',30, 'Cartons', NOW(), DATE_ADD(NOW(), INTERVAL 3 DAY),'Delivered'),
  (2, 1, 'Roti and Adana Kabab','Not collected in time',25, 'Packs', DATE_SUB(NOW(), INTERVAL 3 DAY), DATE_SUB(NOW(), INTERVAL 1 DAY),'Expired');

INSERT INTO Reservations (Donation_ID, Recipient_ID, Requested_Quantity, Status) VALUES
  (1, 1, 25, 'Completed'),
  (1, 2, 10, 'Confirmed'),
  (2, 1, 20, 'Confirmed'),
  (5, 2, 30, 'Completed'),
  (4, 1, 10, 'Cancelled');

INSERT INTO Pickup_Assignments (Reservation_ID, Volunteer_ID, Scheduled_at, Status) VALUES
  (1, 1, NOW(),'Completed'),
  (2, 2, DATE_ADD(NOW(), INTERVAL 1 DAY), 'Assigned'),
  (4, 1, NOW(), 'Completed');

INSERT INTO Deliveries (Assignment_ID, Delivered_at, Delivered_Quantity, Outcome, Notes) VALUES
  (1, NOW(), 25,'Delivered', 'Received by Hope Kitchen staff'),
  (3, NOW(), 30,'Delivered', 'Delivered to shelter reception');

INSERT INTO Feedback (Reservation_ID, Organization_ID, Rating, Comments) VALUES
  (1, 1, 5, 'Fresh bread and on time'),
  (4, 3, 4, 'Good quality, slightly late');

-- 3. VIEWS
--    Remaining quantity is calculated, never stored, to keep 3NF.

CREATE VIEW v_Donation_Details AS
SELECT d.Donation_ID, d.Title, d.Descriptions, c.Category_Name, o.Organization_ID AS Donor_ID, o.Organization_Name AS Donor, o.City, d.Quantity, d.Unit,
COALESCE(SUM(r.Requested_Quantity), 0) AS Reserved_Quantity,
d.Quantity - COALESCE(SUM(r.Requested_Quantity), 0) AS Remaining_Quantity, d.Listed_at, d.Expiry_at, d.Status 
FROM Donations d
JOIN Organizations o ON o.Organization_ID = d.Organization_ID
JOIN Food_Categories c ON c.Category_ID = d.Category_ID
LEFT JOIN Reservations r ON r.Donation_ID = d.Donation_ID AND r.Status <> 'Cancelled'
GROUP BY d.Donation_ID, o.Organization_ID, c.Category_ID;

CREATE VIEW v_Reservation_Details AS
SELECT r.Reservation_ID, r.Donation_ID, d.Title, d.Unit, dorg.Organization_Name AS Donor, r.Recipient_ID, rorg.Organization_Name AS Recipient,
r.Requested_Quantity, r.Reserved_at, r.Status AS Reservation_Status,
pa.Assignment_ID, v.Volunteer_ID, vu.Full_Name AS Volunteer,
pa.Scheduled_at, pa.Status AS Pickup_Status,
dl.Delivered_Quantity, dl.Outcome FROM Reservations r
JOIN Donations d ON d.Donation_ID = r.Donation_ID
JOIN Organizations dorg ON dorg.Organization_ID = d.Organization_ID
JOIN Recipient_Profiles rp ON rp.Recipient_ID = r.Recipient_ID
JOIN Organizations rorg ON rorg.Organization_ID = rp.Organization_ID
LEFT JOIN Pickup_Assignments pa ON pa.Reservation_ID = r.Reservation_ID
LEFT JOIN Volunteers v ON v.Volunteer_ID = pa.Volunteer_ID
LEFT JOIN Users vu ON vu.User_ID = v.User_ID
LEFT JOIN Deliveries dl ON dl.Assignment_ID = pa.Assignment_ID;

-- 4. TRIGGER AND PROCEDURES
--    Concurrency: every procedure runs as one transaction and locks the rows it changes with FOR UPDATE, always in this order:
--    donation, reservation, pickup, volunteer. READ COMMITTED avoids gap locks. Call the procedures with autocommit ON (the JDBC default).
-- DELIMITER makes MySQL treat // (not ;) as the end of a trigger or procedure

DELIMITER //
-- Safety net: expired food can never be reserved, even by a direct INSERT

CREATE TRIGGER trg_No_Expired_Reservation
BEFORE INSERT ON Reservations FOR EACH ROW
BEGIN
IF (SELECT Expiry_at FROM Donations WHERE Donation_ID = NEW.Donation_ID) <= NOW() THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Donation has expired';
END IF;
END//

-- Recalculates a donation's status from its reservations (used by the procedures below)
CREATE PROCEDURE sp_Refresh_Donation_Status(IN p_Donation_ID INT)
BEGIN
DECLARE v_Total DECIMAL(10,2);
DECLARE v_Current VARCHAR(20);
DECLARE v_Reserved DECIMAL(10,2);
DECLARE v_Active INT;
DECLARE v_NotCollected INT;
DECLARE v_NotDone INT;

SELECT Quantity, Status INTO v_Total, v_Current FROM Donations WHERE Donation_ID = p_Donation_ID FOR UPDATE;

IF v_Current NOT IN ('Expired','Cancelled') THEN
SELECT COALESCE(SUM(Requested_Quantity), 0), COUNT(*),
COALESCE(SUM(Status NOT IN ('Collected','Completed')), 0),
COALESCE(SUM(Status <> 'Completed'), 0)
INTO v_Reserved, v_Active, v_NotCollected, v_NotDone
FROM Reservations WHERE Donation_ID = p_Donation_ID AND Status <> 'Cancelled' FOR UPDATE;

UPDATE Donations SET Status = CASE
WHEN v_Active = 0 THEN 'Available'
WHEN v_Reserved < v_Total THEN 'Partially_Reserved'
WHEN v_NotDone = 0 THEN 'Delivered'
WHEN v_NotCollected = 0 THEN 'Collected'
ELSE 'Reserved' END
WHERE Donation_ID = p_Donation_ID;
END IF;
END//

-- Recipient reserves food:   CALL sp_Reserve_Donation(3, 1, 5, @new_id);
CREATE PROCEDURE sp_Reserve_Donation(
IN  p_Donation_ID INT,
IN  p_Recipient_ID INT,
IN  p_Qty DECIMAL(10,2),
OUT p_Reservation_ID INT)
BEGIN
DECLARE v_Total DECIMAL(10,2);
DECLARE v_Status VARCHAR(20);
DECLARE v_Verified VARCHAR(20);
DECLARE v_Reserved DECIMAL(10,2);
DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
ROLLBACK;
RESIGNAL;
END;

SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;

-- lock the donation: other reservations of this food wait here
SELECT Quantity, Status INTO v_Total, v_Status FROM Donations WHERE Donation_ID = p_Donation_ID FOR UPDATE;
IF v_Status IS NULL OR v_Status NOT IN ('Available','Partially_Reserved') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Donation is not available';
END IF;

SELECT Verification_Status INTO v_Verified FROM Recipient_Profiles WHERE Recipient_ID = p_Recipient_ID;
IF v_Verified IS NULL OR v_Verified <> 'Verified' THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Recipient is not verified';
END IF;

SELECT COALESCE(SUM(Requested_Quantity), 0) INTO v_Reserved FROM Reservations WHERE Donation_ID = p_Donation_ID AND Status <> 'Cancelled';
IF p_Qty <= 0 OR p_Qty > v_Total - v_Reserved THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Requested quantity exceeds what is left';
END IF;

INSERT INTO Reservations (Donation_ID, Recipient_ID, Requested_Quantity, Status)
VALUES (p_Donation_ID, p_Recipient_ID, p_Qty, 'Confirmed');
SET p_Reservation_ID = LAST_INSERT_ID();

CALL sp_Refresh_Donation_Status(p_Donation_ID);
COMMIT;
END//

-- Cancel a reservation:   CALL sp_Cancel_Reservation(3);
CREATE PROCEDURE sp_Cancel_Reservation(IN p_Reservation_ID INT)
BEGIN
DECLARE v_Donation_ID INT;
DECLARE v_Lock DECIMAL(10,2);
DECLARE v_ResStatus VARCHAR(20);
DECLARE v_Assignment_ID INT;
DECLARE v_AssignStatus VARCHAR(20);
DECLARE v_Volunteer_ID INT;
DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
ROLLBACK;
RESIGNAL;
END;

SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;

SELECT Donation_ID INTO v_Donation_ID FROM Reservations WHERE Reservation_ID = p_Reservation_ID;
IF v_Donation_ID IS NULL THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Reservation not found';
END IF;

SELECT Quantity INTO v_Lock FROM Donations WHERE Donation_ID = v_Donation_ID FOR UPDATE;
SELECT Status INTO v_ResStatus FROM Reservations WHERE Reservation_ID = p_Reservation_ID FOR UPDATE;
IF v_ResStatus NOT IN ('Pending','Confirmed') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only Pending or Confirmed reservations can be cancelled';
END IF;

SELECT Assignment_ID, Status, Volunteer_ID INTO v_Assignment_ID, v_AssignStatus, v_Volunteer_ID
FROM Pickup_Assignments WHERE Reservation_ID = p_Reservation_ID FOR UPDATE;
IF v_Assignment_ID IS NOT NULL THEN
IF v_AssignStatus <> 'Assigned' THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pickup already started, reservation cannot be cancelled';
END IF;
UPDATE Pickup_Assignments SET Status = 'Failed' WHERE Assignment_ID = v_Assignment_ID;
END IF;

UPDATE Reservations SET Status = 'Cancelled' WHERE Reservation_ID = p_Reservation_ID;
CALL sp_Refresh_Donation_Status(v_Donation_ID);

  -- free the volunteer
UPDATE Volunteers SET Availability_Status = 'Available' WHERE Volunteer_ID = v_Volunteer_ID AND Availability_Status = 'Busy';

COMMIT;
END//

-- Coordinator assigns a volunteer:   CALL sp_Assign_Volunteer(3, 1, DATE_ADD(NOW(), INTERVAL 1 DAY));
CREATE PROCEDURE sp_Assign_Volunteer(
IN p_Reservation_ID INT,
IN p_Volunteer_ID INT,
IN p_Scheduled_at DATETIME)
BEGIN
DECLARE v_ResStatus VARCHAR(20);
DECLARE v_VolStatus VARCHAR(20);
DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
ROLLBACK;
RESIGNAL;
END;

SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;

SELECT Status INTO v_ResStatus FROM Reservations WHERE Reservation_ID = p_Reservation_ID FOR UPDATE;
IF v_ResStatus IS NULL OR v_ResStatus <> 'Confirmed' THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Reservation must be Confirmed before a pickup is assigned';
END IF;

SELECT Availability_Status INTO v_VolStatus FROM Volunteers WHERE Volunteer_ID = p_Volunteer_ID FOR UPDATE;
IF v_VolStatus IS NULL OR v_VolStatus <> 'Available' THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Volunteer is not available';
END IF;

INSERT INTO Pickup_Assignments (Reservation_ID, Volunteer_ID, Scheduled_at)
VALUES (p_Reservation_ID, p_Volunteer_ID, p_Scheduled_at);
UPDATE Volunteers SET Availability_Status = 'Busy' WHERE Volunteer_ID = p_Volunteer_ID;

COMMIT;
END//

-- Volunteer picks the food up:   CALL sp_Mark_Picked_Up(2);
CREATE PROCEDURE sp_Mark_Picked_Up(IN p_Assignment_ID INT)
BEGIN
DECLARE v_Reservation_ID INT;
DECLARE v_Donation_ID INT;
DECLARE v_Lock DECIMAL(10,2);
DECLARE v_ResStatus VARCHAR(20);
DECLARE v_AssignStatus VARCHAR(20);
DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
ROLLBACK;
RESIGNAL;
END;

SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;

SELECT pa.Reservation_ID, r.Donation_ID INTO v_Reservation_ID, v_Donation_ID FROM Pickup_Assignments pa JOIN Reservations r ON r.Reservation_ID = pa.Reservation_ID
WHERE pa.Assignment_ID = p_Assignment_ID;
IF v_Reservation_ID IS NULL THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assignment not found';
END IF;

SELECT Quantity INTO v_Lock FROM Donations WHERE Donation_ID = v_Donation_ID FOR UPDATE;
SELECT Status INTO v_ResStatus FROM Reservations WHERE Reservation_ID = v_Reservation_ID FOR UPDATE;
SELECT Status INTO v_AssignStatus FROM Pickup_Assignments WHERE Assignment_ID = p_Assignment_ID FOR UPDATE;
IF v_AssignStatus <> 'Assigned' OR v_ResStatus <> 'Confirmed' THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assignment is not waiting for pickup';
END IF;

UPDATE Pickup_Assignments SET Status = 'Picked_Up' WHERE Assignment_ID = p_Assignment_ID;
UPDATE Reservations SET Status = 'Collected' WHERE Reservation_ID = v_Reservation_ID;
CALL sp_Refresh_Donation_Status(v_Donation_ID);

COMMIT;
END//

-- Volunteer records the delivery. Delivered = full quantity, Partial = some,
-- Failed = none (the reservation is cancelled so the food can be offered again).
--   CALL sp_Record_Delivery(2, 10, 'Delivered', 'Handed to kitchen staff');
CREATE PROCEDURE sp_Record_Delivery(
  IN p_Assignment_ID INT,
  IN p_Qty DECIMAL(10,2),
  IN p_Outcome VARCHAR(10),
  IN p_Notes VARCHAR(300))
BEGIN
DECLARE v_Reservation_ID INT;
DECLARE v_Donation_ID INT;
DECLARE v_Volunteer_ID INT;
DECLARE v_Lock  DECIMAL(10,2);
DECLARE v_Requested DECIMAL(10,2);
DECLARE v_AssignStatus VARCHAR(20);
DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
ROLLBACK;
RESIGNAL;
END;

SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;

SELECT pa.Reservation_ID, r.Donation_ID, pa.Volunteer_ID INTO v_Reservation_ID, v_Donation_ID, v_Volunteer_ID
FROM Pickup_Assignments pa JOIN Reservations r ON r.Reservation_ID = pa.Reservation_ID WHERE pa.Assignment_ID = p_Assignment_ID;
IF v_Reservation_ID IS NULL THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Assignment not found';
END IF;

SELECT Quantity INTO v_Lock FROM Donations WHERE Donation_ID = v_Donation_ID FOR UPDATE;
SELECT Requested_Quantity INTO v_Requested FROM Reservations WHERE Reservation_ID = v_Reservation_ID FOR UPDATE;
SELECT Status INTO v_AssignStatus FROM Pickup_Assignments WHERE Assignment_ID = p_Assignment_ID FOR UPDATE;

IF v_AssignStatus <> 'Picked_Up' THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Food must be picked up before a delivery is recorded';
END IF;
IF NOT ((p_Outcome = 'Delivered' AND p_Qty = v_Requested)
OR (p_Outcome = 'Partial'   AND p_Qty > 0 AND p_Qty < v_Requested)
OR (p_Outcome = 'Failed'    AND p_Qty = 0)) THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Delivered quantity does not match the outcome';
END IF;

INSERT INTO Deliveries (Assignment_ID, Delivered_at, Delivered_Quantity, Outcome, Notes)
VALUES (p_Assignment_ID, NOW(), p_Qty, p_Outcome, p_Notes);

UPDATE Pickup_Assignments SET Status = IF(p_Outcome = 'Failed', 'Failed', 'Completed') WHERE Assignment_ID = p_Assignment_ID;
UPDATE Reservations SET Status = IF(p_Outcome = 'Failed', 'Cancelled', 'Completed') WHERE Reservation_ID = v_Reservation_ID;
CALL sp_Refresh_Donation_Status(v_Donation_ID);

UPDATE Volunteers SET Availability_Status = 'Available'
WHERE Volunteer_ID = v_Volunteer_ID AND Availability_Status = 'Busy';

COMMIT;
END//

-- Donor changes the quantity (never below what is already reserved):
--   CALL sp_Update_Donation_Quantity(4, 60);
CREATE PROCEDURE sp_Update_Donation_Quantity(
IN p_Donation_ID INT,
IN p_New_Qty DECIMAL(10,2))
BEGIN
DECLARE v_Status  VARCHAR(20);
DECLARE v_Reserved DECIMAL(10,2);
DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
ROLLBACK;
RESIGNAL;
END;

SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;

SELECT Status INTO v_Status FROM Donations WHERE Donation_ID = p_Donation_ID FOR UPDATE;
IF v_Status IS NULL OR v_Status NOT IN ('Available','Partially_Reserved','Reserved') THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This donation can no longer be edited';
END IF;

SELECT COALESCE(SUM(Requested_Quantity), 0) INTO v_Reserved FROM Reservations WHERE Donation_ID = p_Donation_ID AND Status <> 'Cancelled' FOR UPDATE;
IF p_New_Qty <= 0 OR p_New_Qty < v_Reserved THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'New quantity is lower than the amount already reserved';
END IF;

UPDATE Donations SET Quantity = p_New_Qty WHERE Donation_ID = p_Donation_ID;
CALL sp_Refresh_Donation_Status(p_Donation_ID);

COMMIT;
END//

-- Administrator activates or deactivates a user:   CALL sp_Set_User_Active(11, FALSE);
CREATE PROCEDURE sp_Set_User_Active(IN p_User_ID INT, IN p_Active BOOLEAN)
BEGIN
DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
ROLLBACK;
RESIGNAL;
END;

START TRANSACTION;
UPDATE Users SET Is_active = p_Active WHERE User_ID = p_User_ID;
UPDATE Volunteers SET Availability_Status = IF(p_Active, 'Available', 'Inactive') WHERE User_ID = p_User_ID;
COMMIT;
END//

-- Expires overdue food, cancels its open reservations and frees the volunteers.
-- Runs every hour through the event below.   CALL sp_Expire_Donations();
CREATE PROCEDURE sp_Expire_Donations()
BEGIN
DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
ROLLBACK;
RESIGNAL;
END;

SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;

UPDATE Donations SET Status = 'Expired' WHERE Expiry_at <= NOW() AND Status IN ('Available','Partially_Reserved','Reserved');

UPDATE Volunteers v
JOIN Pickup_Assignments pa ON pa.Volunteer_ID = v.Volunteer_ID AND pa.Status = 'Assigned'
JOIN Reservations r ON r.Reservation_ID = pa.Reservation_ID
JOIN Donations d ON d.Donation_ID = r.Donation_ID AND d.Status = 'Expired'
SET v.Availability_Status = 'Available' WHERE v.Availability_Status = 'Busy';

UPDATE Pickup_Assignments pa
JOIN Reservations r ON r.Reservation_ID = pa.Reservation_ID
JOIN Donations d ON d.Donation_ID = r.Donation_ID AND d.Status = 'Expired'
SET pa.Status = 'Failed' WHERE pa.Status = 'Assigned';

UPDATE Reservations r
JOIN Donations d ON d.Donation_ID = r.Donation_ID AND d.Status = 'Expired'
SET r.Status = 'Cancelled' WHERE r.Status IN ('Pending','Confirmed');

COMMIT;
END//

CREATE EVENT ev_Expire_Donations
ON SCHEDULE EVERY 1 HOUR
DO CALL sp_Expire_Donations()//

DELIMITER ;

-- 5. REPORTS

-- Q1. Food that can be reserved right now
SELECT Donation_ID, Title, Donor, Remaining_Quantity, Unit, Expiry_at FROM v_Donation_Details
WHERE Status IN ('Available','Partially_Reserved') AND Expiry_at > NOW() AND Remaining_Quantity > 0
ORDER BY Expiry_at;

-- Q2. Donations and total quantity by category
SELECT Category_Name, COUNT(*) AS Donations, SUM(Quantity) AS Total_Quantity FROM v_Donation_Details GROUP BY Category_Name ORDER BY Total_Quantity DESC;

-- Q3. Donations per status
SELECT Status, COUNT(*) AS Total FROM Donations GROUP BY Status;

-- Q4. Donations expiring within 48 hours
SELECT Donation_ID, Title, Expiry_at FROM Donations WHERE Status IN ('Available','Partially_Reserved')
AND Expiry_at BETWEEN NOW() AND DATE_ADD(NOW(), INTERVAL 48 HOUR);

-- Q5. Reservations with donor, recipient and volunteer
SELECT Reservation_ID, Title, Donor, Recipient, Requested_Quantity, Reservation_Status, Volunteer FROM v_Reservation_Details ORDER BY Reserved_at DESC;

-- Q6. Volunteer ranking by completed pickups
SELECT u.Full_Name AS Volunteer, COUNT(pa.Assignment_ID) AS Completed_Pickups FROM Volunteers v
JOIN Users u ON u.User_ID = v.User_ID
LEFT JOIN Pickup_Assignments pa ON pa.Volunteer_ID = v.Volunteer_ID AND pa.Status = 'Completed'
GROUP BY u.User_ID, u.Full_Name ORDER BY Completed_Pickups DESC;

-- Q7. Food delivered to each recipient
SELECT Recipient, SUM(Delivered_Quantity) AS Total_Delivered
FROM v_Reservation_Details WHERE Outcome IN ('Delivered','Partial')
GROUP BY Recipient ORDER BY Total_Delivered DESC;

-- Q8. Delivered quantity per month
SELECT DATE_FORMAT(Delivered_at, '%Y-%m') AS Month, SUM(Delivered_Quantity) AS Total_Delivered FROM Deliveries 
WHERE Outcome IN ('Delivered','Partial') GROUP BY Month ORDER BY Month;

-- Q9. Average rating per donor
SELECT o.Organization_Name AS Donor, ROUND(AVG(f.Rating), 2) AS Avg_Rating, COUNT(*) AS Reviews FROM Feedback f JOIN Organizations o ON o.Organization_ID = f.Organization_ID
GROUP BY o.Organization_ID, o.Organization_Name;

-- Q10. Subquery: donors with no active donation
SELECT Organization_Name FROM Organizations o WHERE Organization_type IN ('Donor','Both')
AND NOT EXISTS (SELECT 1 FROM Donations d WHERE d.Organization_ID = o.Organization_ID AND d.Status IN ('Available','Partially_Reserved'));

-- Q11. Confirmed reservations that still need a volunteer
SELECT Reservation_ID, Title, Recipient FROM v_Reservation_Details WHERE Reservation_Status = 'Confirmed' AND Assignment_ID IS NULL;

/*
-- 6. TEST STATEMENTS (each one below FAILS)
--    Coordinator verifies a recipient (a plain UPDATE is enough):
--    UPDATE Recipient_Profiles SET Verification_Status = 'Verified' WHERE Recipient_ID = 3;

INSERT INTO Donations (Organization_ID, Category_ID, Title, Quantity, Unit, Expiry_at) VALUES (1, 1, 'Bad quantity', -5, 'Pcs', '2030-12-01 00:00:00');             
-- quantity must be above 0
INSERT INTO Donations (Organization_ID, Category_ID, Title, Quantity, Unit, Listed_at, Expiry_at) VALUES (1, 1, 'Bad dates', 5, 'Pcs', '2030-12-01 00:00:00', '2030-11-01 00:00:00');  
-- expiry before listing
INSERT INTO Users (Role_ID, Organization_ID, Full_Name, Email, Password_hash) VALUES (2, 1, 'Duplicate', 'hamza@tehzeeb.pk', 'x');                           
-- email already used
INSERT INTO Reservations (Donation_ID, Recipient_ID, Requested_Quantity) VALUES (999, 1, 5);                                                            
-- donation does not exist
INSERT INTO Reservations (Donation_ID, Recipient_ID, Requested_Quantity) VALUES (6, 1, 5);                                                              
-- trigger: expired donation
INSERT INTO Feedback (Reservation_ID, Organization_ID, Rating) VALUES (1, 1, 9);  
-- rating must be 1 to 5
INSERT INTO Feedback (Reservation_ID, Organization_ID, Rating) VALUES (1, 1, 4);  
-- already reviewed
INSERT INTO Pickup_Assignments (Reservation_ID, Volunteer_ID, Scheduled_at) VALUES (1, 2, DATE_ADD(NOW(), INTERVAL 1 DAY));                                
-- reservation already has a pickup
CALL sp_Reserve_Donation(3, 3, 5, @id);                                          
-- recipient 3 is not verified
CALL sp_Reserve_Donation(3, 1, 500, @id);                                        
-- more than what is left
CALL sp_Assign_Volunteer(3, 3, DATE_ADD(NOW(), INTERVAL 1 DAY));                 
-- volunteer 3 is inactive
CALL sp_Update_Donation_Quantity(1, 20);                                         
-- below the 35 already reserved
*/