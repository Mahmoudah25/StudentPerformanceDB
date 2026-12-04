/* 04 - Triggers for rules that span tables (CHECK constraints cannot do this).
   All are set-based, so multi-row inserts are validated correctly. */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
USE StudentPerformanceDB;
GO
CREATE OR ALTER TRIGGER dbo.trg_Grades_Validate ON dbo.Grades AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Exams x ON x.ExamID = i.ExamID
               WHERE i.Score > x.MaximumScore)
        THROW 50001, 'Score exceeds the exam MaximumScore.', 1;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Exams x ON x.ExamID = i.ExamID
               WHERE NOT EXISTS (SELECT 1 FROM dbo.Enrollments e
                                 WHERE e.StudentID = i.StudentID AND e.CourseID = x.CourseID
                                   AND e.AcademicYear = x.AcademicYear AND e.AcademicTerm = x.AcademicTerm))
        THROW 50002, 'Student is not enrolled in this course for the exam term.', 1;
END;
GO
CREATE OR ALTER TRIGGER dbo.trg_Submissions_Validate ON dbo.AssignmentSubmissions AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Assignments a ON a.AssignmentID = i.AssignmentID
               WHERE i.Score > a.MaximumScore)
        THROW 50003, 'Score exceeds the assignment MaximumScore.', 1;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Assignments a ON a.AssignmentID = i.AssignmentID
               WHERE NOT EXISTS (SELECT 1 FROM dbo.Enrollments e
                                 WHERE e.StudentID = i.StudentID AND e.CourseID = a.CourseID
                                   AND e.AcademicYear = a.AcademicYear AND e.AcademicTerm = a.AcademicTerm))
        THROW 50004, 'Student is not enrolled in this course for the assignment term.', 1;
    IF EXISTS (SELECT 1 FROM inserted i JOIN dbo.Assignments a ON a.AssignmentID = i.AssignmentID
               WHERE CAST(i.SubmissionDate AS DATE) < a.AssignedDate
                  OR (i.SubmissionStatus = 'Submitted' AND CAST(i.SubmissionDate AS DATE) > a.DueDate)
                  OR (i.SubmissionStatus = 'Late' AND CAST(i.SubmissionDate AS DATE) <= a.DueDate))
        THROW 50005, 'SubmissionDate is inconsistent with the assignment dates or status.', 1;
END;
GO
CREATE OR ALTER TRIGGER dbo.trg_Attendance_Validate ON dbo.Attendance AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i
               WHERE NOT EXISTS (SELECT 1 FROM dbo.Enrollments e
                                 WHERE e.StudentID = i.StudentID AND e.CourseID = i.CourseID
                                   AND e.AcademicYear = i.AcademicYear AND e.AcademicTerm = i.AcademicTerm))
        THROW 50006, 'Student is not enrolled in this course for the attendance term.', 1;
END;
GO
-- Editing an exam must not invalidate existing grades; weights per offering cannot exceed 100%.
CREATE OR ALTER TRIGGER dbo.trg_Exams_Validate ON dbo.Exams AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM dbo.Exams x
               WHERE EXISTS (SELECT 1 FROM inserted i WHERE i.CourseID = x.CourseID
                             AND i.AcademicYear = x.AcademicYear AND i.AcademicTerm = x.AcademicTerm)
               GROUP BY x.CourseID, x.AcademicYear, x.AcademicTerm
               HAVING SUM(x.WeightPercentage) > 100)
        THROW 50007, 'Total exam weight for a course offering exceeds 100%.', 1;
    IF EXISTS (SELECT 1 FROM inserted x JOIN dbo.Grades g ON g.ExamID = x.ExamID
               WHERE g.Score > x.MaximumScore
                  OR NOT EXISTS (SELECT 1 FROM dbo.Enrollments e
                                 WHERE e.StudentID = g.StudentID AND e.CourseID = x.CourseID
                                   AND e.AcademicYear = x.AcademicYear AND e.AcademicTerm = x.AcademicTerm))
        THROW 50008, 'Exam change would invalidate existing grades.', 1;
END;
GO
CREATE OR ALTER TRIGGER dbo.trg_Assignments_Validate ON dbo.Assignments AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted a JOIN dbo.AssignmentSubmissions s ON s.AssignmentID = a.AssignmentID
               WHERE s.Score > a.MaximumScore
                  OR CAST(s.SubmissionDate AS DATE) < a.AssignedDate
                  OR (s.SubmissionStatus = 'Submitted' AND CAST(s.SubmissionDate AS DATE) > a.DueDate)
                  OR (s.SubmissionStatus = 'Late' AND CAST(s.SubmissionDate AS DATE) <= a.DueDate)
                  OR NOT EXISTS (SELECT 1 FROM dbo.Enrollments e
                                 WHERE e.StudentID = s.StudentID AND e.CourseID = a.CourseID
                                   AND e.AcademicYear = a.AcademicYear AND e.AcademicTerm = a.AcademicTerm))
        THROW 50009, 'Assignment change would invalidate existing submissions.', 1;
END;
GO
-- Keep history: an enrollment with academic records cannot be removed or moved.
CREATE OR ALTER TRIGGER dbo.trg_Enrollments_Protect ON dbo.Enrollments AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    ;WITH Lost AS (   -- offerings that no longer exist after this statement
        SELECT StudentID, CourseID, AcademicYear, AcademicTerm FROM deleted
        EXCEPT
        SELECT StudentID, CourseID, AcademicYear, AcademicTerm FROM inserted)
    SELECT * INTO #Lost FROM Lost;

    IF EXISTS (SELECT 1 FROM #Lost l JOIN dbo.Attendance t
                 ON t.StudentID = l.StudentID AND t.CourseID = l.CourseID
                AND t.AcademicYear = l.AcademicYear AND t.AcademicTerm = l.AcademicTerm)
       OR EXISTS (SELECT 1 FROM #Lost l JOIN dbo.Exams x
                    ON x.CourseID = l.CourseID AND x.AcademicYear = l.AcademicYear AND x.AcademicTerm = l.AcademicTerm
                  JOIN dbo.Grades g ON g.ExamID = x.ExamID AND g.StudentID = l.StudentID)
       OR EXISTS (SELECT 1 FROM #Lost l JOIN dbo.Assignments a
                    ON a.CourseID = l.CourseID AND a.AcademicYear = l.AcademicYear AND a.AcademicTerm = l.AcademicTerm
                  JOIN dbo.AssignmentSubmissions s ON s.AssignmentID = a.AssignmentID AND s.StudentID = l.StudentID)
        THROW 50010, 'Enrollment has academic records. Set EnrollmentStatus = ''Withdrawn'' instead.', 1;
END;
GO
