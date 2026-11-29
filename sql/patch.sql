USE Foodredistribution_system;

-- 1. Indexes for the filters used by the views, reports and the hourly expiry job
CREATE INDEX idx_don_status_expiry ON Donations (Status, Expiry_at);
CREATE INDEX idx_res_don_status ON Reservations (Donation_ID, Status);

DELIMITER //

-- 2. sp_Assign_Volunteer: also refuse a pickup scheduled at or after the food's expiry
--    (the page already checks this in demo mode). The expiry read is not locked, so the lock order is unchanged.
DROP PROCEDURE IF EXISTS sp_Assign_Volunteer//
CREATE PROCEDURE sp_Assign_Volunteer(
IN p_Reservation_ID INT,
IN p_Volunteer_ID INT,
IN p_Scheduled_at DATETIME)
BEGIN
DECLARE v_ResStatus VARCHAR(20);
DECLARE v_VolStatus VARCHAR(20);
DECLARE v_Expiry DATETIME;
DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
ROLLBACK;
RESIGNAL;
END;

SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;

SELECT d.Expiry_at INTO v_Expiry FROM Reservations r JOIN Donations d ON d.Donation_ID = r.Donation_ID WHERE r.Reservation_ID = p_Reservation_ID;
IF v_Expiry IS NOT NULL AND p_Scheduled_at >= v_Expiry THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pickup is scheduled after the food expires';
END IF;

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

-- 3. sp_Set_User_Active: do not suspend a volunteer who has an open pickup, and do not mark a
--    volunteer Available on reactivation when they still have one.
DROP PROCEDURE IF EXISTS sp_Set_User_Active//
CREATE PROCEDURE sp_Set_User_Active(IN p_User_ID INT, IN p_Active BOOLEAN)
BEGIN
DECLARE v_Open INT DEFAULT 0;
DECLARE EXIT HANDLER FOR SQLEXCEPTION
BEGIN
ROLLBACK;
RESIGNAL;
END;

START TRANSACTION;
SELECT COUNT(*) INTO v_Open FROM Pickup_Assignments pa JOIN Volunteers v ON v.Volunteer_ID = pa.Volunteer_ID
WHERE v.User_ID = p_User_ID AND pa.Status IN ('Assigned','Picked_Up');
IF NOT p_Active AND v_Open > 0 THEN
SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This volunteer has an open pickup. Cancel or finish it first';
END IF;

UPDATE Users SET Is_active = p_Active WHERE User_ID = p_User_ID;
UPDATE Volunteers SET Availability_Status = CASE WHEN NOT p_Active THEN 'Inactive' WHEN v_Open > 0 THEN 'Busy' ELSE 'Available' END
WHERE User_ID = p_User_ID;
COMMIT;
END//

DELIMITER ;