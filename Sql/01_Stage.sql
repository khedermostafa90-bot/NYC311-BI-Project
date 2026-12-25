-- 1. مسح الداتابيز القديمة لو موجودة وإنشاء داتابيز جديدة نظيفة للمشروع
DROP DATABASE IF EXISTS NYC311_DW;
GO

CREATE DATABASE NYC311_DW;
GO

USE NYC311_DW;
GO

-- 2. إنشاء جدول الـ Staging الفاضي لاستقبال البيانات من SSIS
CREATE TABLE stg_ServiceRequests (
    unique_key VARCHAR(100),
    created_date VARCHAR(100),
    complaint_type VARCHAR(255),
    borough VARCHAR(100),
    status VARCHAR(100),
    -- عمود إضافي هنملاه جوه SSIS باستخدام Derived Column (UPPER)
    borough_clean NVARCHAR(100)
);
GO