/* 01 - Create the database. Safe to re-run: it never drops anything. */
USE master;
GO
IF DB_ID(N'StudentPerformanceDB') IS NULL
    CREATE DATABASE StudentPerformanceDB;
GO
