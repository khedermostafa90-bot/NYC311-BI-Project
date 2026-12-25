USE NYC311_DW;
GO

-- ============================================================
-- 1. مسح الجداول والـ View لو موجودين لإعادة البناء بنظافة
-- ============================================================
DROP VIEW IF EXISTS vw_ServiceRequests_Analytics;
DROP TABLE IF EXISTS FactServiceRequests;
DROP TABLE IF EXISTS DimDate;
DROP TABLE IF EXISTS DimBorough;
DROP TABLE IF EXISTS DimComplaint;
GO

-- ============================================================
-- 2. إنشاء جداول الأبعاد (Dimension Tables)
-- ============================================================

-- أ) جدول التاريخ (DimDate)
CREATE TABLE DimDate (
    DateKey INT PRIMARY KEY,           -- بصيغة YYYYMMDD مثل 20261220
    FullDate DATE NOT NULL,
    YearNum INT NOT NULL,
    MonthNum INT NOT NULL,
    MonthName VARCHAR(20) NOT NULL,
    DayNum INT NOT NULL,
    DayOfWeekName VARCHAR(20) NOT NULL
);

-- ب) جدول الأحياء (DimBorough)
CREATE TABLE DimBorough (
    BoroughKey INT IDENTITY(1,1) PRIMARY KEY,
    BoroughName VARCHAR(100) NOT NULL,
    BoroughCode VARCHAR(10) NOT NULL
);

-- ج) جدول نوع وحالة الشكوى (DimComplaint)
CREATE TABLE DimComplaint (
    ComplaintKey INT IDENTITY(1,1) PRIMARY KEY,
    ComplaintType VARCHAR(255) NOT NULL,
    RequestStatus VARCHAR(100) NOT NULL
);
GO

-- ============================================================
-- 3. إنشاء جدول الحقائق (Fact Table)
-- ============================================================
CREATE TABLE FactServiceRequests (
    FactKey BIGINT IDENTITY(1,1) PRIMARY KEY,
    UniqueRequestID VARCHAR(100) NOT NULL,
    DateKey INT NOT NULL FOREIGN KEY REFERENCES DimDate(DateKey),
    BoroughKey INT NOT NULL FOREIGN KEY REFERENCES DimBorough(BoroughKey),
    ComplaintKey INT NOT NULL FOREIGN KEY REFERENCES DimComplaint(ComplaintKey),
    ComplaintCount INT NOT NULL DEFAULT 1 -- Measure (KPI)
);
GO

-- ============================================================
-- 4. تعبئة جداول الأبعاد (ETL: Staging -> Dimensions)
-- ============================================================

-- تعبئة DimDate مع تنظيف التواريخ الفارغة
INSERT INTO DimDate (DateKey, FullDate, YearNum, MonthNum, MonthName, DayNum, DayOfWeekName)
SELECT DISTINCT
    CAST(CONVERT(VARCHAR(8), TRY_CAST(created_date AS DATETIME), 112) AS INT) AS DateKey,
    CAST(TRY_CAST(created_date AS DATETIME) AS DATE) AS FullDate,
    YEAR(TRY_CAST(created_date AS DATETIME)) AS YearNum,
    MONTH(TRY_CAST(created_date AS DATETIME)) AS MonthNum,
    DATENAME(MONTH, TRY_CAST(created_date AS DATETIME)) AS MonthName,
    DAY(TRY_CAST(created_date AS DATETIME)) AS DayNum,
    DATENAME(WEEKDAY, TRY_CAST(created_date AS DATETIME)) AS DayOfWeekName
FROM stg_ServiceRequests
WHERE TRY_CAST(created_date AS DATETIME) IS NOT NULL;

-- تعبئة DimBorough مع استبعاد القيم الفارغة أو غير المحددة
INSERT INTO DimBorough (BoroughName, BoroughCode)
SELECT DISTINCT
    UPPER(LTRIM(RTRIM(borough))) AS BoroughName,
    UPPER(LEFT(LTRIM(RTRIM(borough)), 3)) AS BoroughCode
FROM stg_ServiceRequests
WHERE borough IS NOT NULL 
  AND LTRIM(RTRIM(borough)) <> '' 
  AND UPPER(LTRIM(RTRIM(borough))) <> 'UNSPECIFIED';

-- تعبئة DimComplaint مع استبعاد القيم الفارغة
INSERT INTO DimComplaint (ComplaintType, RequestStatus)
SELECT DISTINCT
    LTRIM(RTRIM(complaint_type)) AS ComplaintType,
    ISNULL(NULLIF(LTRIM(RTRIM(status)), ''), 'Unknown') AS RequestStatus
FROM stg_ServiceRequests
WHERE complaint_type IS NOT NULL 
  AND LTRIM(RTRIM(complaint_type)) <> '';
GO

-- ============================================================
-- 5. تعبئة جدول الحقائق (ETL: Staging -> Fact Table)
-- ============================================================
INSERT INTO FactServiceRequests (UniqueRequestID, DateKey, BoroughKey, ComplaintKey, ComplaintCount)
SELECT 
    s.unique_key,
    d.DateKey,
    b.BoroughKey,
    c.ComplaintKey,
    1 AS ComplaintCount
FROM stg_ServiceRequests s
INNER JOIN DimDate d 
    ON CAST(CONVERT(VARCHAR(8), TRY_CAST(s.created_date AS DATETIME), 112) AS INT) = d.DateKey
INNER JOIN DimBorough b 
    ON UPPER(LTRIM(RTRIM(s.borough))) = b.BoroughName
INNER JOIN DimComplaint c 
    ON LTRIM(RTRIM(s.complaint_type)) = c.ComplaintType
    AND ISNULL(NULLIF(LTRIM(RTRIM(s.status)), ''), 'Unknown') = c.RequestStatus
WHERE s.unique_key IS NOT NULL;
GO

-- ============================================================
-- 6. إنشاء الـ Reporting View لتغذية Power BI
-- ============================================================
CREATE VIEW vw_ServiceRequests_Analytics AS
SELECT 
    f.FactKey,
    f.UniqueRequestID,
    d.FullDate,
    d.YearNum,
    d.MonthNum,
    d.MonthName,
    d.DayNum,
    d.DayOfWeekName,
    b.BoroughName,
    b.BoroughCode,
    c.ComplaintType,
    c.RequestStatus,
    f.ComplaintCount
FROM FactServiceRequests f
INNER JOIN DimDate d ON f.DateKey = d.DateKey
INNER JOIN DimBorough b ON f.BoroughKey = b.BoroughKey
INNER JOIN DimComplaint c ON f.ComplaintKey = c.ComplaintKey;
GO

-- ============================================================
-- 7. الاستعلامات الأربعة المطلوبة للتحليل والمناقشة (4 Queries)
-- ============================================================

-- Query 1: تجميع حسب الحي (Aggregation by Borough)
SELECT 
    b.BoroughName,
    SUM(f.ComplaintCount) AS TotalComplaints,
    CAST(SUM(f.ComplaintCount) * 100.0 / (SELECT SUM(ComplaintCount) FROM FactServiceRequests) AS DECIMAL(5,2)) AS PercentageShare
FROM FactServiceRequests f
INNER JOIN DimBorough b ON f.BoroughKey = b.BoroughKey
GROUP BY b.BoroughName
ORDER BY TotalComplaints DESC;

-- Query 2: أكثر 5 أنواع شكاوى تكراراً (Top-N Analysis)
SELECT TOP 5
    c.ComplaintType,
    SUM(f.ComplaintCount) AS TotalComplaints
FROM FactServiceRequests f
INNER JOIN DimComplaint c ON f.ComplaintKey = c.ComplaintKey
GROUP BY c.ComplaintType
ORDER BY TotalComplaints DESC;

-- Query 3: تحليل حسب أيام الأسبوع (JOIN across Fact & DimDate)
SELECT 
    d.DayOfWeekName,
    SUM(f.ComplaintCount) AS TotalComplaints
FROM FactServiceRequests f
INNER JOIN DimDate d ON f.DateKey = d.DateKey
GROUP BY d.DayOfWeekName
ORDER BY TotalComplaints DESC;

-- Query 4: البلاغات المفتوحة أو قيد التنفيذ في حي بروكلين ومانهاتن (Filtered Query with WHERE)
SELECT 
    b.BoroughName,
    c.RequestStatus,
    SUM(f.ComplaintCount) AS TotalComplaints
FROM FactServiceRequests f
INNER JOIN DimBorough b ON f.BoroughKey = b.BoroughKey
INNER JOIN DimComplaint c ON f.ComplaintKey = c.ComplaintKey
WHERE b.BoroughName IN ('BROOKLYN', 'MANHATTAN')
  AND c.RequestStatus <> 'Closed'
GROUP BY b.BoroughName, c.RequestStatus
ORDER BY TotalComplaints DESC;
GO