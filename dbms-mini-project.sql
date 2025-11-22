CREATE DATABASE StudentLeaveManagement;
USE StudentLeaveManagement;

-- TABLES
CREATE TABLE Department (
  dept_id INT AUTO_INCREMENT PRIMARY KEY,
  dept_name VARCHAR(100) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE Faculty (
  faculty_id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(150) NOT NULL,
  email VARCHAR(200),
  designation VARCHAR(100),
  dept_id INT,
  CONSTRAINT fk_faculty_dept FOREIGN KEY (dept_id) REFERENCES Department(dept_id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE Student (
  student_id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(150) NOT NULL,
  email VARCHAR(200),
  year VARCHAR(50),
  dept_id INT,
  CONSTRAINT fk_student_dept FOREIGN KEY (dept_id) REFERENCES Department(dept_id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE LeaveType (
  leave_type_id INT AUTO_INCREMENT PRIMARY KEY,
  type_name VARCHAR(80) NOT NULL,
  max_days INT DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE LeaveApplication (
  leave_id INT AUTO_INCREMENT PRIMARY KEY,
  status VARCHAR(20) NOT NULL DEFAULT 'Pending',
  reason VARCHAR(500),
  start_date DATE NOT NULL,
  end_date DATE NOT NULL,
  student_id INT NOT NULL,
  faculty_id INT DEFAULT NULL,
  leave_type_id INT DEFAULT NULL,
  applied_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  processed_at DATETIME DEFAULT NULL,
  days INT AS (DATEDIFF(end_date, start_date) + 1) VIRTUAL,
  CONSTRAINT fk_leave_student FOREIGN KEY (student_id) REFERENCES Student(student_id) ON DELETE CASCADE,
  CONSTRAINT fk_leave_faculty FOREIGN KEY (faculty_id) REFERENCES Faculty(faculty_id) ON DELETE SET NULL,
  CONSTRAINT fk_leave_type FOREIGN KEY (leave_type_id) REFERENCES LeaveType(leave_type_id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE LeaveAudit (
  audit_id INT AUTO_INCREMENT PRIMARY KEY,
  leave_id INT DEFAULT NULL,
  op_type VARCHAR(100),
  op_time DATETIME DEFAULT CURRENT_TIMESTAMP,
  processed_by INT DEFAULT NULL,
  note VARCHAR(255),
  CONSTRAINT fk_audit_leave FOREIGN KEY (leave_id) REFERENCES LeaveApplication(leave_id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- SAMPLE DATA
INSERT INTO Department (dept_name) VALUES 
('Computer Science'),('Electronics'),('Mechanical'),('Civil'),('Information Technology');

INSERT INTO Faculty (name, email, designation, dept_id) VALUES
('Dr. Alice Smith','alice@college.edu','Professor',1),
('Dr. Bob Johnson','bob@college.edu','Associate Professor',2),
('Dr. Carol White','carol@college.edu','Assistant Professor',3),
('Dr. David Brown','david@college.edu','Professor',4),
('Dr. Emily Green','emily@college.edu','Associate Professor',5);

INSERT INTO Student (name, email, year, dept_id) VALUES
('John Doe','john@college.edu','3rd Year',1),
('Jane Roe','jane@college.edu','2nd Year',1),
('Sam Lee','sam@college.edu','1st Year',2),
('Mary Ann','mary@college.edu','4th Year',3),
('Tom Hardy','tom@college.edu','3rd Year',4);

INSERT INTO LeaveType (type_name, max_days) VALUES
('Sick Leave',15),
('Casual Leave',10),
('Travel Leave',7),
('Study Leave',30),
('Personal Leave',NULL);

INSERT INTO LeaveApplication (status, reason, start_date, end_date, student_id, faculty_id, leave_type_id) VALUES
('Pending','Family function','2025-11-15','2025-11-16',1,1,2),
('Approved','Medical appointment','2025-11-18','2025-11-19',2,1,1),
('Pending','Urgent work','2025-12-01','2025-12-02',3,2,3),
('Rejected','Trip','2025-10-10','2025-10-12',4,3,2),
('Pending','Conference','2025-12-15','2025-12-20',5,4,4);

-- FUNCTION
DELIMITER $$
CREATE FUNCTION fn_total_leaves_for_student(p_student_id INT) RETURNS INT
DETERMINISTIC
BEGIN
  DECLARE v_cnt INT;
  SELECT COUNT(*) INTO v_cnt FROM LeaveApplication WHERE student_id = p_student_id;
  RETURN COALESCE(v_cnt, 0);
END$$
DELIMITER ;

-- PROCEDURES
DELIMITER $$
CREATE PROCEDURE sp_apply_leave_simple(
  IN p_student_id INT,
  IN p_faculty_id INT,
  IN p_leave_type_id INT,
  IN p_start_date DATE,
  IN p_end_date DATE,
  IN p_reason VARCHAR(500),
  OUT p_outmsg VARCHAR(255)
)
BEGIN
  DECLARE v_days INT;
  DECLARE v_exists INT DEFAULT 0;
  IF p_student_id IS NULL OR p_faculty_id IS NULL OR p_start_date IS NULL OR p_end_date IS NULL THEN
    SET p_outmsg = 'Error: Missing required parameters';
  ELSE
    SET v_days = DATEDIFF(p_end_date, p_start_date) + 1;
    IF v_days <= 0 THEN
      SET p_outmsg = 'Invalid date range';
    ELSE
      SELECT COUNT(*) INTO v_exists
      FROM LeaveApplication
      WHERE student_id = p_student_id
        AND start_date = p_start_date
        AND status <> 'Cancelled';
      IF v_exists > 0 THEN
        SET p_outmsg = 'Leave already applied for this start date';
      ELSE
        INSERT INTO LeaveApplication (status, reason, start_date, end_date, student_id, faculty_id, leave_type_id)
        VALUES ('Pending', COALESCE(p_reason, ''), p_start_date, p_end_date, p_student_id, p_faculty_id, p_leave_type_id);
        SET p_outmsg = CONCAT('OK: leave_id=', LAST_INSERT_ID());
      END IF;
    END IF;
  END IF;
END$$
DELIMITER ;

DELIMITER $$
CREATE PROCEDURE sp_process_leave_simple(
  IN p_leave_id INT,
  IN p_action VARCHAR(20),
  IN p_processed_by INT,
  OUT p_outmsg VARCHAR(255)
)
BEGIN
  DECLARE v_exists INT DEFAULT 0;
  SELECT COUNT(*) INTO v_exists FROM LeaveApplication WHERE leave_id = p_leave_id;
  IF v_exists = 0 THEN
    SET p_outmsg = 'Leave not found';
  ELSE
    IF p_action = 'Approve' THEN
      UPDATE LeaveApplication
      SET status = 'Approved', processed_at = NOW(), faculty_id = COALESCE(p_processed_by, faculty_id)
      WHERE leave_id = p_leave_id;
      SET p_outmsg = 'OK: Approved';
    ELSEIF p_action = 'Reject' THEN
      UPDATE LeaveApplication
      SET status = 'Rejected', processed_at = NOW(), faculty_id = COALESCE(p_processed_by, faculty_id)
      WHERE leave_id = p_leave_id;
      SET p_outmsg = 'OK: Rejected';
    ELSEIF p_action = 'Cancel' THEN
      UPDATE LeaveApplication
      SET status = 'Cancelled', processed_at = NOW()
      WHERE leave_id = p_leave_id;
      SET p_outmsg = 'OK: Cancelled';
    ELSE
      SET p_outmsg = 'Unknown action';
    END IF;
  END IF;
END$$
DELIMITER ;

DELIMITER $$
CREATE PROCEDURE sp_get_leaves_by_student(IN p_student_id INT)
BEGIN
  SELECT leave_id, status, reason, DATE_FORMAT(start_date,'%d-%m-%Y') AS start_date, DATE_FORMAT(end_date,'%d-%m-%Y') AS end_date,
         student_id, faculty_id, leave_type_id, applied_at, processed_at, days
  FROM LeaveApplication
  WHERE student_id = p_student_id
  ORDER BY applied_at DESC;
END$$
DELIMITER ;

DELIMITER $$
CREATE PROCEDURE sp_get_leaves_by_faculty(IN p_faculty_id INT)
BEGIN
  SELECT l.leave_id, l.status, l.reason, DATE_FORMAT(l.start_date,'%d-%m-%Y') AS start_date, DATE_FORMAT(l.end_date,'%d-%m-%Y') AS end_date,
         l.student_id, s.name AS student_name, l.faculty_id, f.name AS faculty_name, l.leave_type_id, lt.type_name AS leave_type,
         l.applied_at, l.processed_at, l.days
  FROM LeaveApplication l
  LEFT JOIN Student s ON l.student_id = s.student_id
  LEFT JOIN Faculty f ON l.faculty_id = f.faculty_id
  LEFT JOIN LeaveType lt ON l.leave_type_id = lt.leave_type_id
  WHERE l.faculty_id = p_faculty_id
    AND l.status <> 'Cancelled'
  ORDER BY l.applied_at DESC;
END$$
DELIMITER ;

DELIMITER $$
CREATE PROCEDURE sp_get_leave_types()
BEGIN
  SELECT leave_type_id, type_name, max_days FROM LeaveType ORDER BY leave_type_id;
END$$
DELIMITER ;

DELIMITER $$
CREATE PROCEDURE sp_get_student_details(IN p_student_id INT)
BEGIN
  SELECT s.student_id,
         s.name,
         s.email,
         s.year,
         s.dept_id,
         COALESCE(d.dept_name, '') AS dept_name
  FROM Student s
  LEFT JOIN Department d ON s.dept_id = d.dept_id
  WHERE s.student_id = p_student_id;
END$$
DELIMITER ;

DELIMITER $$
CREATE PROCEDURE sp_get_faculty_details(IN p_faculty_id INT)
BEGIN
  SELECT f.faculty_id,
         f.name,
         f.email,
         f.designation,
         f.dept_id,
         COALESCE(d.dept_name, '') AS dept_name
  FROM Faculty f
  LEFT JOIN Department d ON f.dept_id = d.dept_id
  WHERE f.faculty_id = p_faculty_id;
END$$
DELIMITER ;

-- TRIGGER: audit
DELIMITER $$
CREATE TRIGGER trg_leave_after_update
AFTER UPDATE ON LeaveApplication
FOR EACH ROW
BEGIN
  IF NEW.status <> OLD.status THEN
    INSERT INTO LeaveAudit (leave_id, op_type, processed_by, note)
    VALUES (NEW.leave_id,
            CONCAT('STATUS:', NEW.status),
            NEW.faculty_id,
            CONCAT('Changed from ', OLD.status, ' to ', NEW.status));
  END IF;
END$$
DELIMITER ;

-- VIEWS (for rubric)
CREATE OR REPLACE VIEW v_student_leave_counts AS
SELECT s.student_id, s.name AS student_name, COALESCE(COUNT(l.leave_id),0) AS total_leaves
FROM Student s LEFT JOIN LeaveApplication l ON s.student_id = l.student_id
GROUP BY s.student_id, s.name;

CREATE OR REPLACE VIEW v_students_above_avg AS
SELECT t.student_id, t.student_name, t.total_leaves
FROM (
  SELECT s.student_id, s.name AS student_name, COALESCE(COUNT(l.leave_id),0) AS total_leaves
  FROM Student s LEFT JOIN LeaveApplication l ON s.student_id = l.student_id
  GROUP BY s.student_id, s.name
) AS t
WHERE t.total_leaves > (
  SELECT COALESCE(AVG(cnt),0)
  FROM (SELECT COUNT(*) AS cnt FROM LeaveApplication GROUP BY student_id) AS sub
);

CREATE OR REPLACE VIEW v_approved_by_faculty AS
SELECT f.faculty_id, f.name AS faculty_name, COUNT(l.leave_id) AS approved_count
FROM LeaveApplication l JOIN Faculty f ON l.faculty_id = f.faculty_id
WHERE l.status = 'Approved'
GROUP BY f.faculty_id, f.name;

-- SAFE create/alter user to avoid warning
SELECT COUNT(*) INTO @cnt FROM mysql.user WHERE user='leave_user' AND host='localhost';
SET @sql = IF(@cnt = 0,
  "CREATE USER 'leave_user'@'localhost' IDENTIFIED BY '13jesus1234'",
  "ALTER USER 'leave_user'@'localhost' IDENTIFIED BY '13jesus1234'");
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON StudentLeaveManagement.* TO 'leave_user'@'localhost';
FLUSH PRIVILEGES;

SELECT 'StudentLeaveManagement created successfully with sample data' AS info;