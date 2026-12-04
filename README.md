# Student Performance Predictor: SQL Server Database

Requires SQL Server 2016 SP1 or later (uses `CREATE OR ALTER`). Open each file in SSMS and execute in order:

| # | File | Content |
|---|------|---------|
| 1 | `01_create_database.sql` | Creates `StudentPerformanceDB` |
| 2 | `02_create_tables.sql` | 9 tables, PKs, FKs, constraints |
| 3 | `03_create_indexes.sql` | Indexes |
| 4 | `04_create_triggers.sql` | Cross-table integrity rules |
| 5 | `05_create_views.sql` | `vw_StudentCoursePerformance` |
| 6 | `06_insert_sample_data.sql` | Synthetic test data |
| 7 | `07_analytics_queries.sql` | The 9 analyses |

Scripts 2, 3 and 6 are run once. To start over, drop the database yourself and run from step 1.

## ERD

```mermaid
erDiagram
    Students    ||--o{ Enrollments : has
    Courses     ||--o{ Enrollments : includes
    Courses     ||--o{ Exams : has
    Teachers    ||--o{ Exams : sets
    Students    ||--o{ Grades : receives
    Exams       ||--o{ Grades : produces
    Students    ||--o{ Attendance : has
    Courses     ||--o{ Attendance : tracks
    Courses     ||--o{ Assignments : has
    Teachers    ||--o{ Assignments : creates
    Students    ||--o{ AssignmentSubmissions : makes
    Assignments ||--o{ AssignmentSubmissions : receives
```

## Schema

PK = primary key, FK = foreign key, UQ = unique.

| Table | Key | Foreign keys | Unique | Other columns |
|---|---|---|---|---|
| Students | StudentID | | Email | FirstName, LastName, DateOfBirth, Gender, EnrollmentDate, Department, YearLevel, IsActive |
| Courses | CourseID | | CourseCode; CourseName | Description, CreditHours |
| Teachers | TeacherID | | Email | FirstName, LastName, Specialization, HireDate |
| Enrollments | EnrollmentID | StudentID, CourseID | (Student, Course, Year, Term) | EnrollmentDate, EnrollmentStatus |
| Exams | ExamID | CourseID, TeacherID | (Course, Name, Date) | ExamType, MaximumScore, WeightPercentage, AcademicYear*, AcademicTerm* |
| Grades | GradeID | StudentID, ExamID | (Student, Exam) | Score, GradedAt, Feedback |
| Attendance | AttendanceID | StudentID, CourseID | (Student, Course, Date) | AttendanceStatus, Notes, AcademicYear*, AcademicTerm* |
| Assignments | AssignmentID | CourseID, TeacherID | (Course, Title, AssignedDate) | Description, MaximumScore, AssignedDate, DueDate, AcademicYear*, AcademicTerm* |
| AssignmentSubmissions | SubmissionID | AssignmentID, StudentID | (Assignment, Student) | SubmissionDate, Score, SubmissionStatus, Feedback |

\* Computed from the date. Fall = Sep-Jan, Spring = Feb-Jun, Summer = Jul-Aug.

## Relationships

- **Students and Courses** are many-to-many, resolved by `Enrollments` (one row per student, course, year and term).
- **Courses and Teachers to Exams / Assignments:** each exam or assignment belongs to one course and one teacher.
- **Grades** links a student to an exam; **AssignmentSubmissions** links a student to an assignment.
- **Attendance** links a student to a course on a date.
- A grade, submission or attendance row is accepted only if the student is enrolled in that course in that term (triggers).

## Design decisions

- **No cascading deletes.** History is kept; use `IsActive = 0` or `Withdrawn`.
- **3NF.** Averages, attendance rates and final results are not stored; the view derives them. `EnrollmentStatus` is a recorded decision, not recalculated automatically.
- **Renamed column:** `Students.AcademicYear` became `YearLevel` (1-4).
- **NULLs:** a missed exam has no grade row; a missing assignment has `NULL` score and status `Missing`. Decide explicitly how to treat these in pandas rather than filling zeros by default.
- **Not modelled** (the scope is fixed at 9 tables): departments lookup, academic-terms table, and teacher-per-course-offering.

## Using it for Machine Learning

Read `dbo.vw_StudentCoursePerformance` (one row per enrollment).

- Target: `FinalExamPercent`, or pass/fail from `EnrollmentStatus`.
- Features: `PreFinalPercent`, `AttendancePercent`, assignment columns, and aggregates from **earlier** terms (`TermOrder`).
- Do not use `ExamPercent` or `EnrollmentStatus` as features: they include the final exam (target leakage).
- Attendance and assignment columns cover the whole term; to predict mid-term, aggregate only rows dated before the prediction date.
- Split train/test by student or by term, not by random rows.
- The data is synthetic, with relationships built in on purpose. It is suitable for testing the pipeline, not for drawing conclusions about real students.
