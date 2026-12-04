/* 07 - Analytical queries. Grades are compared as percentages (Score / MaximumScore). */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
USE StudentPerformanceDB;
GO

-- 1. Average exam grade per student
SELECT s.StudentID, s.FirstName, s.LastName, COUNT(g.GradeID) AS GradedExams,
       CAST(AVG(g.Score * 100.0 / x.MaximumScore) AS DECIMAL(5,2)) AS AvgPercent
FROM dbo.Students s
LEFT JOIN dbo.Grades g ON g.StudentID = s.StudentID
LEFT JOIN dbo.Exams  x ON x.ExamID = g.ExamID
GROUP BY s.StudentID, s.FirstName, s.LastName
ORDER BY AvgPercent DESC;

-- 2. Average grade per course
SELECT c.CourseID, c.CourseCode, c.CourseName,
       COUNT(DISTINCT g.StudentID) AS Students,
       CAST(AVG(g.Score * 100.0 / x.MaximumScore) AS DECIMAL(5,2)) AS AvgPercent
FROM dbo.Courses c
LEFT JOIN dbo.Exams  x ON x.CourseID = c.CourseID
LEFT JOIN dbo.Grades g ON g.ExamID = x.ExamID
GROUP BY c.CourseID, c.CourseCode, c.CourseName
ORDER BY AvgPercent DESC;

-- 3. Attendance percentage per student (Excused excluded, Late counts as attended)
SELECT s.StudentID, s.FirstName, s.LastName, COUNT(a.AttendanceID) AS Sessions,
       CAST(100.0 * SUM(CASE WHEN a.AttendanceStatus IN ('Present','Late') THEN 1 ELSE 0 END)
            / NULLIF(SUM(CASE WHEN a.AttendanceStatus <> 'Excused' THEN 1 ELSE 0 END), 0) AS DECIMAL(5,2)) AS AttendancePercent
FROM dbo.Students s
LEFT JOIN dbo.Attendance a ON a.StudentID = s.StudentID
GROUP BY s.StudentID, s.FirstName, s.LastName
ORDER BY AttendancePercent;

-- 4. Five highest and five lowest performing students
WITH P AS (
    SELECT StudentID, AVG(ExamPercent) AS AvgPercent
    FROM dbo.vw_StudentCoursePerformance
    WHERE EnrollmentStatus <> 'Withdrawn' AND ExamPercent IS NOT NULL
    GROUP BY StudentID),
R AS (
    SELECT *, ROW_NUMBER() OVER (ORDER BY AvgPercent DESC, StudentID) AS TopRank,
              ROW_NUMBER() OVER (ORDER BY AvgPercent ASC,  StudentID) AS BottomRank
    FROM P)
SELECT CASE WHEN R.TopRank <= 5 THEN 'Top' ELSE 'Bottom' END AS GroupName,
       s.StudentID, s.FirstName, s.LastName, CAST(R.AvgPercent AS DECIMAL(5,2)) AS AvgPercent
FROM R JOIN dbo.Students s ON s.StudentID = R.StudentID
WHERE R.TopRank <= 5 OR R.BottomRank <= 5
ORDER BY R.AvgPercent DESC;

-- 5. Declining performance: latest term at least 5 points below the previous one,
--    and also below that student's first term
WITH T AS (
    SELECT StudentID, TermOrder, AVG(ExamPercent) AS TermAvg
    FROM dbo.vw_StudentCoursePerformance
    WHERE EnrollmentStatus <> 'Withdrawn' AND ExamPercent IS NOT NULL
    GROUP BY StudentID, TermOrder),
H AS (
    SELECT *, LAG(TermAvg) OVER (PARTITION BY StudentID ORDER BY TermOrder) AS PrevAvg,
              FIRST_VALUE(TermAvg) OVER (PARTITION BY StudentID ORDER BY TermOrder
                                         ROWS UNBOUNDED PRECEDING) AS FirstAvg,
              ROW_NUMBER() OVER (PARTITION BY StudentID ORDER BY TermOrder DESC) AS rn
    FROM T)
SELECT s.StudentID, s.FirstName, s.LastName,
       CAST(H.FirstAvg AS DECIMAL(5,2)) AS FirstTerm,
       CAST(H.PrevAvg  AS DECIMAL(5,2)) AS PreviousTerm,
       CAST(H.TermAvg  AS DECIMAL(5,2)) AS LatestTerm,
       CAST(H.TermAvg - H.PrevAvg AS DECIMAL(5,2)) AS Change
FROM H JOIN dbo.Students s ON s.StudentID = H.StudentID
WHERE H.rn = 1 AND H.TermAvg <= H.PrevAvg - 5 AND H.TermAvg < H.FirstAvg
ORDER BY Change;

-- 6. Assignment completion rate per course (denominator = recorded submission rows, incl. 'Missing')
SELECT c.CourseCode, c.CourseName, COUNT(*) AS Expected,
       SUM(CASE WHEN sb.SubmissionStatus <> 'Missing' THEN 1 ELSE 0 END) AS Completed,
       SUM(CASE WHEN sb.SubmissionStatus = 'Late' THEN 1 ELSE 0 END) AS LateCount,
       CAST(100.0 * SUM(CASE WHEN sb.SubmissionStatus <> 'Missing' THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS CompletionPercent
FROM dbo.AssignmentSubmissions sb
JOIN dbo.Assignments a ON a.AssignmentID = sb.AssignmentID
JOIN dbo.Courses c ON c.CourseID = a.CourseID
GROUP BY c.CourseCode, c.CourseName
ORDER BY CompletionPercent;

-- 7. Exam score distribution by exam type
WITH B AS (
    SELECT x.ExamType,
           CASE WHEN g.Score * 100.0 / x.MaximumScore >= 85 THEN '1) 85-100'
                WHEN g.Score * 100.0 / x.MaximumScore >= 75 THEN '2) 75-84'
                WHEN g.Score * 100.0 / x.MaximumScore >= 65 THEN '3) 65-74'
                WHEN g.Score * 100.0 / x.MaximumScore >= 50 THEN '4) 50-64'
                ELSE '5) Below 50' END AS Band
    FROM dbo.Grades g JOIN dbo.Exams x ON x.ExamID = g.ExamID)
SELECT ExamType, Band, COUNT(*) AS Students,
       CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY ExamType) AS DECIMAL(5,2)) AS PercentOfType
FROM B
GROUP BY ExamType, Band
ORDER BY ExamType, Band;

-- 8a. Pearson correlation between attendance % and exam %
SELECT COUNT(*) AS N,
       (COUNT(*) * SUM(a*g) - SUM(a)*SUM(g))
       / NULLIF(SQRT(COUNT(*)*SUM(a*a) - SUM(a)*SUM(a)) * SQRT(COUNT(*)*SUM(g*g) - SUM(g)*SUM(g)), 0) AS PearsonR
FROM (SELECT CAST(AttendancePercent AS FLOAT) AS a, CAST(ExamPercent AS FLOAT) AS g
      FROM dbo.vw_StudentCoursePerformance
      WHERE AttendancePercent IS NOT NULL AND ExamPercent IS NOT NULL
        AND EnrollmentStatus <> 'Withdrawn') d;

-- 8b. Average exam % by attendance band
SELECT b.Band, COUNT(*) AS Enrollments, CAST(AVG(v.ExamPercent) AS DECIMAL(5,2)) AS AvgExamPercent
FROM dbo.vw_StudentCoursePerformance v
CROSS APPLY (SELECT CASE WHEN v.AttendancePercent >= 90 THEN '1) 90-100'
                         WHEN v.AttendancePercent >= 75 THEN '2) 75-89'
                         WHEN v.AttendancePercent >= 60 THEN '3) 60-74'
                         ELSE '4) Below 60' END AS Band) b
WHERE v.AttendancePercent IS NOT NULL AND v.ExamPercent IS NOT NULL AND v.EnrollmentStatus <> 'Withdrawn'
GROUP BY b.Band
ORDER BY b.Band;

-- 9. Students at academic risk: one point per warning sign; listed when score >= 2
WITH M AS (
    SELECT StudentID,
           AVG(ExamPercent) AS ExamAvg,
           AVG(AttendancePercent) AS AttendanceAvg,
           AVG(AssignmentCompletionPercent) AS CompletionAvg,
           SUM(CASE WHEN EnrollmentStatus = 'Failed' THEN 1 ELSE 0 END) AS FailedCourses
    FROM dbo.vw_StudentCoursePerformance
    WHERE EnrollmentStatus <> 'Withdrawn'
    GROUP BY StudentID)
SELECT s.StudentID, s.FirstName, s.LastName,
       CAST(M.ExamAvg AS DECIMAL(5,2)) AS ExamAvg,
       CAST(M.AttendanceAvg AS DECIMAL(5,2)) AS AttendanceAvg,
       CAST(M.CompletionAvg AS DECIMAL(5,2)) AS CompletionAvg,
       M.FailedCourses, r.RiskScore,
       CASE WHEN r.RiskScore >= 3 THEN 'High' ELSE 'Medium' END AS RiskLevel
FROM M
JOIN dbo.Students s ON s.StudentID = M.StudentID AND s.IsActive = 1
CROSS APPLY (SELECT CASE WHEN M.ExamAvg < 60 THEN 1 ELSE 0 END
                  + CASE WHEN M.AttendanceAvg < 75 THEN 1 ELSE 0 END
                  + CASE WHEN M.CompletionAvg < 70 THEN 1 ELSE 0 END
                  + CASE WHEN M.FailedCourses >= 1 THEN 1 ELSE 0 END AS RiskScore) r
WHERE r.RiskScore >= 2
ORDER BY r.RiskScore DESC, M.ExamAvg;
GO
