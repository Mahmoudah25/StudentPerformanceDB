/* 03 - Indexes. Columns that already lead a PK/UNIQUE constraint are not indexed twice. */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
USE StudentPerformanceDB;
GO
CREATE INDEX IX_Enrollments_Course   ON dbo.Enrollments (CourseID, AcademicYear, AcademicTerm) INCLUDE (StudentID, EnrollmentStatus);
CREATE INDEX IX_Exams_Course_Term    ON dbo.Exams (CourseID, AcademicYear, AcademicTerm) INCLUDE (MaximumScore, WeightPercentage, ExamType);
CREATE INDEX IX_Exams_Teacher        ON dbo.Exams (TeacherID);
CREATE INDEX IX_Exams_Date           ON dbo.Exams (ExamDate);
CREATE INDEX IX_Grades_Exam          ON dbo.Grades (ExamID) INCLUDE (StudentID, Score);
CREATE INDEX IX_Attendance_Course    ON dbo.Attendance (CourseID, AttendanceDate) INCLUDE (StudentID, AttendanceStatus);
CREATE INDEX IX_Assignments_Course   ON dbo.Assignments (CourseID, AcademicYear, AcademicTerm) INCLUDE (MaximumScore, DueDate);
CREATE INDEX IX_Assignments_Teacher  ON dbo.Assignments (TeacherID);
CREATE INDEX IX_Submissions_Student  ON dbo.AssignmentSubmissions (StudentID) INCLUDE (AssignmentID, Score, SubmissionStatus);
CREATE INDEX IX_Students_Department  ON dbo.Students (Department, YearLevel) INCLUDE (IsActive);
GO
