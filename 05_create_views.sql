/* 05 - Views. One row per enrollment, ready for pandas.read_sql.
   Each fact table is aggregated separately first to avoid row multiplication. */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
USE StudentPerformanceDB;
GO
CREATE OR ALTER VIEW dbo.vw_StudentCoursePerformance
AS
WITH ExamAgg AS (
    SELECT g.StudentID, x.CourseID, x.AcademicYear, x.AcademicTerm,
        -- weighted average over the exams that have a grade
        SUM(g.Score * 100.0 / x.MaximumScore * x.WeightPercentage) / SUM(x.WeightPercentage) AS ExamPercent,
        -- same, excluding the Final: safe ML feature (no target leakage)
        SUM(CASE WHEN x.ExamType <> 'Final' THEN g.Score * 100.0 / x.MaximumScore * x.WeightPercentage END)
          / NULLIF(SUM(CASE WHEN x.ExamType <> 'Final' THEN x.WeightPercentage END), 0) AS PreFinalPercent,
        MAX(CASE WHEN x.ExamType = 'Final' THEN g.Score * 100.0 / x.MaximumScore END) AS FinalExamPercent
    FROM dbo.Grades g JOIN dbo.Exams x ON x.ExamID = g.ExamID
    GROUP BY g.StudentID, x.CourseID, x.AcademicYear, x.AcademicTerm),
AttAgg AS (
    SELECT StudentID, CourseID, AcademicYear, AcademicTerm,
        COUNT(*) AS SessionsRecorded,
        -- Present and Late count as attended; Excused sessions are left out of the denominator
        100.0 * SUM(CASE WHEN AttendanceStatus IN ('Present','Late') THEN 1 ELSE 0 END)
          / NULLIF(SUM(CASE WHEN AttendanceStatus <> 'Excused' THEN 1 ELSE 0 END), 0) AS AttendancePercent
    FROM dbo.Attendance
    GROUP BY StudentID, CourseID, AcademicYear, AcademicTerm),
SubAgg AS (
    SELECT s.StudentID, a.CourseID, a.AcademicYear, a.AcademicTerm,
        100.0 * SUM(CASE WHEN s.SubmissionStatus <> 'Missing' THEN 1 ELSE 0 END) / COUNT(*) AS CompletionPercent,
        AVG(s.Score * 100.0 / a.MaximumScore) AS AssignmentPercent
    FROM dbo.AssignmentSubmissions s JOIN dbo.Assignments a ON a.AssignmentID = s.AssignmentID
    GROUP BY s.StudentID, a.CourseID, a.AcademicYear, a.AcademicTerm)
SELECT e.EnrollmentID, e.StudentID, e.CourseID, e.AcademicYear, e.AcademicTerm,
    CAST(LEFT(e.AcademicYear,4) AS INT) * 10
      + CASE e.AcademicTerm WHEN 'Fall' THEN 1 WHEN 'Spring' THEN 2 ELSE 3 END AS TermOrder,
    e.EnrollmentStatus,
    CAST(x.ExamPercent      AS DECIMAL(5,2)) AS ExamPercent,
    CAST(x.PreFinalPercent  AS DECIMAL(5,2)) AS PreFinalPercent,
    CAST(x.FinalExamPercent AS DECIMAL(5,2)) AS FinalExamPercent,
    CAST(t.AttendancePercent AS DECIMAL(5,2)) AS AttendancePercent,
    t.SessionsRecorded,
    CAST(s.CompletionPercent AS DECIMAL(5,2)) AS AssignmentCompletionPercent,
    CAST(s.AssignmentPercent AS DECIMAL(5,2)) AS AssignmentAvgPercent
FROM dbo.Enrollments e
LEFT JOIN ExamAgg x ON x.StudentID=e.StudentID AND x.CourseID=e.CourseID AND x.AcademicYear=e.AcademicYear AND x.AcademicTerm=e.AcademicTerm
LEFT JOIN AttAgg  t ON t.StudentID=e.StudentID AND t.CourseID=e.CourseID AND t.AcademicYear=e.AcademicYear AND t.AcademicTerm=e.AcademicTerm
LEFT JOIN SubAgg  s ON s.StudentID=e.StudentID AND s.CourseID=e.CourseID AND s.AcademicYear=e.AcademicYear AND s.AcademicTerm=e.AcademicTerm;
GO
