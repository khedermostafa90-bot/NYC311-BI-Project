# NYC311-BI-Project# NYC 311 Service Requests - End-to-End BI Solution

## Project Overview
- Decision Maker: NYC 311 Operations & Field Maintenance Manager.
- Objective: Identify high-demand boroughs, recurring complaint types, and peak days to optimize field crew allocation.
- Primary KPI: Total Valid Service Requests (ComplaintCount).

## Repository Structure
- Data/: Raw CSV dataset (nyc_311.csv - 150,000 records).
- SSIS/: Integration Services package extracting CSV data, standardizing borough names via Derived Column (UPPER([borough])), and loading into staging.
- SQL/:
  - 01_Stage.sql: Creates NYC311_DW database and stg_ServiceRequests table.
  - 02_Warehouse.sql: Builds Star Schema (FactServiceRequests, DimDate, DimBorough, DimComplaint), creates vw_ServiceRequests_Analytics, and runs 4 analytical queries.
- PowerBI/: Single-page interactive dashboard (NYC311_Dashboard.pbix) connected to the SQL reporting view.
- Presentation/: Final project slides and execution screenshots.

## Key Findings
1. Brooklyn accounts for the highest volume of requests (140,385 / 31.25%), followed by Queens (102,287 / 22.79%).
2. Illegal Parking is the top complaint type (76,107 requests).
3. Wednesday is the peak day of the week (71,040 requests).
