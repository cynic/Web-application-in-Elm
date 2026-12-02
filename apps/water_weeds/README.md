# WaterWeeds

Reusable CBC workbook and data-normalization utilities retained from the
original Mongo-backed application.

- `WaterWeeds.Migration.Workbook` reads the Excel workbook and extracts Drive
  file IDs.
- `WaterWeeds.DataNormalizer` normalizes legacy field names, identifiers, dates,
  and coordinates for CSV and ETL imports.

MongoDB, GridFS, and the legacy importer have been removed. SQL writes are
handled by `apps/cbc_data`.
