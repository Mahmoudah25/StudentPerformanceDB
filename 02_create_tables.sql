/* 02 - Tables, primary keys, foreign keys and constraints. Run once on an empty database.

   Decisions:
   - All foreign keys use NO ACTION: academic history must never disappear through a cascade.
     Deactivate a student (IsActive = 0) or mark an enrollment 'Withdrawn' instead of deleting.
   - IDENTITY keys never change, so ON UPDATE is NO ACTION too.
   - Students.YearLevel is the year of study (1-4). It is renamed from 'AcademicYear' so it is not
     confused with the calendar academic year ('2025-2026') used elsewhere.
   - Academic year/term of exams, assignments and attendance is a persisted computed column taken
     from the date, so it can never contradict the date.
     Fall = Sep-Jan, Spring = Feb-Jun, Summer = Jul-Aug.
*/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
USE StudentPerformanceDB;
GO
SET XACT_ABORT ON;
BEGIN TRANSACTION;

CREATE TABLE dbo.Students (
    StudentID       INT IDENTITY(1,1) NOT NULL,
    FirstName       NVARCHAR(50)  NOT NULL,
    LastName        NVARCHAR(50)  NOT NULL,
    Email           NVARCHAR(254) NOT NULL,
    DateOfBirth     DATE          NOT NULL,
    Gender          CHAR(1)       NOT NULL,
    EnrollmentDate  DATE          NOT NULL CONSTRAINT DF_Students_EnrollmentDate DEFAULT (CAST(SYSDATETIME() AS DATE)),
    Department      NVARCHAR(80)  NOT NULL,
    YearLevel       TINYINT       NOT NULL CONSTRAINT DF_Students_YearLevel DEFAULT (1),
    IsActive        BIT           NOT NULL CONSTRAINT DF_Students_IsActive DEFAULT (1),
    CONSTRAINT PK_Students PRIMARY KEY CLUSTERED (StudentID),
    CONSTRAINT UQ_Students_Email UNIQUE (Email),
    CONSTRAINT CK_Students_Email CHECK (Email LIKE N'%_@_%._%'),
    CONSTRAINT CK_Students_Gender CHECK (Gender IN ('M','F')),
    CONSTRAINT CK_Students_YearLevel CHECK (YearLevel BETWEEN 1 AND 4),
    CONSTRAINT CK_Students_Dates CHECK (DateOfBirth >= '1950-01-01'
        AND DATEADD(YEAR, 15, DateOfBirth) <= EnrollmentDate)
);

CREATE TABLE dbo.Courses (
    CourseID     INT IDENTITY(1,1) NOT NULL,
    CourseName   NVARCHAR(100) NOT NULL,
    CourseCode   VARCHAR(10)   NOT NULL,
    Description  NVARCHAR(500) NULL,
    CreditHours  TINYINT       NOT NULL CONSTRAINT DF_Courses_CreditHours DEFAULT (3),
    CONSTRAINT PK_Courses PRIMARY KEY CLUSTERED (CourseID),
    CONSTRAINT UQ_Courses_Code UNIQUE (CourseCode),
    CONSTRAINT UQ_Courses_Name UNIQUE (CourseName),
    CONSTRAINT CK_Courses_CreditHours CHECK (CreditHours BETWEEN 1 AND 6)
);

CREATE TABLE dbo.Teachers (
    TeacherID       INT IDENTITY(1,1) NOT NULL,
    FirstName       NVARCHAR(50)  NOT NULL,
    LastName        NVARCHAR(50)  NOT NULL,
    Email           NVARCHAR(254) NOT NULL,
    Specialization  NVARCHAR(100) NOT NULL,
    HireDate        DATE          NOT NULL,
    CONSTRAINT PK_Teachers PRIMARY KEY CLUSTERED (TeacherID),
    CONSTRAINT UQ_Teachers_Email UNIQUE (Email),
    CONSTRAINT CK_Teachers_Email CHECK (Email LIKE N'%_@_%._%'),
    CONSTRAINT CK_Teachers_HireDate CHECK (HireDate >= '1970-01-01' AND HireDate <= CAST(SYSDATETIME() AS DATE))
);

CREATE TABLE dbo.Enrollments (
    EnrollmentID      INT IDENTITY(1,1) NOT NULL,
    StudentID         INT         NOT NULL,
    CourseID          INT         NOT NULL,
    EnrollmentDate    DATE        NOT NULL CONSTRAINT DF_Enrollments_Date DEFAULT (CAST(SYSDATETIME() AS DATE)),
    AcademicTerm      VARCHAR(6)  NOT NULL,
    AcademicYear      CHAR(9)     NOT NULL,
    EnrollmentStatus  VARCHAR(10) NOT NULL CONSTRAINT DF_Enrollments_Status DEFAULT ('Enrolled'),
    CONSTRAINT PK_Enrollments PRIMARY KEY CLUSTERED (EnrollmentID),
    -- No duplicate enrollment in the same offering; a retake in another term is allowed.
    CONSTRAINT UQ_Enrollments_Offering UNIQUE (StudentID, CourseID, AcademicYear, AcademicTerm),
    CONSTRAINT FK_Enrollments_Students FOREIGN KEY (StudentID) REFERENCES dbo.Students (StudentID),
    CONSTRAINT FK_Enrollments_Courses  FOREIGN KEY (CourseID)  REFERENCES dbo.Courses (CourseID),
    CONSTRAINT CK_Enrollments_Term CHECK (AcademicTerm IN ('Fall','Spring','Summer')),
    CONSTRAINT CK_Enrollments_Year CHECK (AcademicYear LIKE '20[0-9][0-9]-20[0-9][0-9]'
        AND TRY_CAST(RIGHT(AcademicYear,4) AS INT) = TRY_CAST(LEFT(AcademicYear,4) AS INT) + 1),
    CONSTRAINT CK_Enrollments_Status CHECK (EnrollmentStatus IN ('Enrolled','Completed','Failed','Withdrawn'))
);

CREATE TABLE dbo.Exams (
    ExamID            INT IDENTITY(1,1) NOT NULL,
    CourseID          INT           NOT NULL,
    TeacherID         INT           NOT NULL,
    ExamName          NVARCHAR(100) NOT NULL,
    ExamType          VARCHAR(10)   NOT NULL,
    ExamDate          DATE          NOT NULL,   -- future (scheduled) exams are allowed
    MaximumScore      DECIMAL(6,2)  NOT NULL CONSTRAINT DF_Exams_Max DEFAULT (100),
    WeightPercentage  DECIMAL(5,2)  NOT NULL,
    AcademicYear AS CAST(CAST(YEAR(ExamDate) - CASE WHEN MONTH(ExamDate) >= 9 THEN 0 ELSE 1 END AS CHAR(4)) + '-'
                       + CAST(YEAR(ExamDate) + CASE WHEN MONTH(ExamDate) >= 9 THEN 1 ELSE 0 END AS CHAR(4)) AS CHAR(9)) PERSISTED,
    AcademicTerm AS CAST(CASE WHEN MONTH(ExamDate) IN (9,10,11,12,1) THEN 'Fall'
                              WHEN MONTH(ExamDate) BETWEEN 2 AND 6 THEN 'Spring' ELSE 'Summer' END AS VARCHAR(6)) PERSISTED,
    CONSTRAINT PK_Exams PRIMARY KEY CLUSTERED (ExamID),
    CONSTRAINT UQ_Exams_Course_Name_Date UNIQUE (CourseID, ExamName, ExamDate),
    CONSTRAINT FK_Exams_Courses  FOREIGN KEY (CourseID)  REFERENCES dbo.Courses (CourseID),
    CONSTRAINT FK_Exams_Teachers FOREIGN KEY (TeacherID) REFERENCES dbo.Teachers (TeacherID),
    CONSTRAINT CK_Exams_Type CHECK (ExamType IN ('Quiz','Midterm','Final','Practical')),
    CONSTRAINT CK_Exams_Max CHECK (MaximumScore > 0 AND MaximumScore <= 1000),
    CONSTRAINT CK_Exams_Weight CHECK (WeightPercentage > 0 AND WeightPercentage <= 100)
);

CREATE TABLE dbo.Grades (
    GradeID    INT IDENTITY(1,1) NOT NULL,
    StudentID  INT           NOT NULL,
    ExamID     INT           NOT NULL,
    Score      DECIMAL(6,2)  NOT NULL,   -- an absent student has no row (not a fake zero)
    GradedAt   DATETIME2(0)  NOT NULL CONSTRAINT DF_Grades_GradedAt DEFAULT (SYSDATETIME()),
    Feedback   NVARCHAR(500) NULL,
    CONSTRAINT PK_Grades PRIMARY KEY CLUSTERED (GradeID),
    CONSTRAINT UQ_Grades_Student_Exam UNIQUE (StudentID, ExamID),
    CONSTRAINT FK_Grades_Students FOREIGN KEY (StudentID) REFERENCES dbo.Students (StudentID),
    CONSTRAINT FK_Grades_Exams    FOREIGN KEY (ExamID)    REFERENCES dbo.Exams (ExamID),
    CONSTRAINT CK_Grades_Score CHECK (Score >= 0)   -- upper bound is enforced by trigger
);

CREATE TABLE dbo.Attendance (
    AttendanceID      INT IDENTITY(1,1) NOT NULL,
    StudentID         INT           NOT NULL,
    CourseID          INT           NOT NULL,
    AttendanceDate    DATE          NOT NULL,
    AttendanceStatus  VARCHAR(7)    NOT NULL,
    Notes             NVARCHAR(250) NULL,
    AcademicYear AS CAST(CAST(YEAR(AttendanceDate) - CASE WHEN MONTH(AttendanceDate) >= 9 THEN 0 ELSE 1 END AS CHAR(4)) + '-'
                       + CAST(YEAR(AttendanceDate) + CASE WHEN MONTH(AttendanceDate) >= 9 THEN 1 ELSE 0 END AS CHAR(4)) AS CHAR(9)) PERSISTED,
    AcademicTerm AS CAST(CASE WHEN MONTH(AttendanceDate) IN (9,10,11,12,1) THEN 'Fall'
                              WHEN MONTH(AttendanceDate) BETWEEN 2 AND 6 THEN 'Spring' ELSE 'Summer' END AS VARCHAR(6)) PERSISTED,
    CONSTRAINT PK_Attendance PRIMARY KEY CLUSTERED (AttendanceID),
    CONSTRAINT UQ_Attendance_Student_Course_Date UNIQUE (StudentID, CourseID, AttendanceDate),
    CONSTRAINT FK_Attendance_Students FOREIGN KEY (StudentID) REFERENCES dbo.Students (StudentID),
    CONSTRAINT FK_Attendance_Courses  FOREIGN KEY (CourseID)  REFERENCES dbo.Courses (CourseID),
    CONSTRAINT CK_Attendance_Status CHECK (AttendanceStatus IN ('Present','Absent','Late','Excused')),
    CONSTRAINT CK_Attendance_Date CHECK (AttendanceDate <= CAST(SYSDATETIME() AS DATE))
);

CREATE TABLE dbo.Assignments (
    AssignmentID     INT IDENTITY(1,1) NOT NULL,
    CourseID         INT            NOT NULL,
    TeacherID        INT            NOT NULL,
    AssignmentTitle  NVARCHAR(150)  NOT NULL,
    Description      NVARCHAR(1000) NULL,
    MaximumScore     DECIMAL(6,2)   NOT NULL CONSTRAINT DF_Assignments_Max DEFAULT (100),
    AssignedDate     DATE           NOT NULL CONSTRAINT DF_Assignments_Assigned DEFAULT (CAST(SYSDATETIME() AS DATE)),
    DueDate          DATE           NOT NULL,
    AcademicYear AS CAST(CAST(YEAR(AssignedDate) - CASE WHEN MONTH(AssignedDate) >= 9 THEN 0 ELSE 1 END AS CHAR(4)) + '-'
                       + CAST(YEAR(AssignedDate) + CASE WHEN MONTH(AssignedDate) >= 9 THEN 1 ELSE 0 END AS CHAR(4)) AS CHAR(9)) PERSISTED,
    AcademicTerm AS CAST(CASE WHEN MONTH(AssignedDate) IN (9,10,11,12,1) THEN 'Fall'
                              WHEN MONTH(AssignedDate) BETWEEN 2 AND 6 THEN 'Spring' ELSE 'Summer' END AS VARCHAR(6)) PERSISTED,
    CONSTRAINT PK_Assignments PRIMARY KEY CLUSTERED (AssignmentID),
    CONSTRAINT UQ_Assignments_Course_Title_Date UNIQUE (CourseID, AssignmentTitle, AssignedDate),
    CONSTRAINT FK_Assignments_Courses  FOREIGN KEY (CourseID)  REFERENCES dbo.Courses (CourseID),
    CONSTRAINT FK_Assignments_Teachers FOREIGN KEY (TeacherID) REFERENCES dbo.Teachers (TeacherID),
    CONSTRAINT CK_Assignments_Max CHECK (MaximumScore > 0 AND MaximumScore <= 1000),
    CONSTRAINT CK_Assignments_Dates CHECK (DueDate >= AssignedDate)
);

CREATE TABLE dbo.AssignmentSubmissions (
    SubmissionID      INT IDENTITY(1,1) NOT NULL,
    AssignmentID      INT           NOT NULL,
    StudentID         INT           NOT NULL,
    SubmissionDate    DATETIME2(0)  NULL,
    Score             DECIMAL(6,2)  NULL,       -- NULL = not graded yet, or missing
    SubmissionStatus  VARCHAR(9)    NOT NULL CONSTRAINT DF_Submissions_Status DEFAULT ('Submitted'),
    Feedback          NVARCHAR(500) NULL,
    CONSTRAINT PK_AssignmentSubmissions PRIMARY KEY CLUSTERED (SubmissionID),
    CONSTRAINT UQ_Submissions_Assignment_Student UNIQUE (AssignmentID, StudentID),
    CONSTRAINT FK_Submissions_Assignments FOREIGN KEY (AssignmentID) REFERENCES dbo.Assignments (AssignmentID),
    CONSTRAINT FK_Submissions_Students    FOREIGN KEY (StudentID)    REFERENCES dbo.Students (StudentID),
    CONSTRAINT CK_Submissions_Status CHECK (SubmissionStatus IN ('Submitted','Late','Missing')),
    CONSTRAINT CK_Submissions_Score CHECK (Score IS NULL OR Score >= 0),
    CONSTRAINT CK_Submissions_Consistency CHECK (
        (SubmissionStatus = 'Missing' AND SubmissionDate IS NULL AND Score IS NULL)
        OR (SubmissionStatus IN ('Submitted','Late') AND SubmissionDate IS NOT NULL))
);

COMMIT TRANSACTION;
GO
