# CBC Data Issues Register

Source: `data/CBCDPv25.xlsx` and `data/Survey database pictures/`
Inspected: 2026-12-01

This file records data-quality issues, approximate prevalence, decisions, and
questions for the CBC domain experts.

## Workbook shape

Data rows exclude the header row and blank rows:

| Sheet | Data rows |
|---|---:|
| Surveys | 1,919 |
| SurveyImages | 1,472 |
| SurveyWeedAgent | 2,165 |
| SiteInspections | 781 |
| Sites | 781 |
| SiteInspectionWeeds | 3,905 |
| Locations | 569 |
| Municipalities | 213 |
| Districts | 52 |
| Regions | 9 |
| Countries | 262 |
| Continents | 7 |
| Weednames | 85 |
| ControlAgents | 19 |
| SurveyControlAgents | 904 |
| WHMeasurements | 113 |
| WHMeasurementsReadings | 1,130 |
| BAR | 376 |
| Implementers | 74 |

`Projects`, `ProjectAreas`, `Areas`, `AreaSites`, and `AreaLocations` contain
headers but no data. `Sheet54` is empty. `whmcounter` contains five rows but is
not a survey-data source.

The picture directory contains 546 images across 2008, 2012, and 2013.

## CBC guidance

- The site tab is important: locality, weed presence/absence, and date.
- The `SurveyWeedAgent` tab is important because it carries the biocontrol
  agent code for a survey/weed observation.
- `Locations`, `Municipalities`, `Districts`, `Regions`, `Countries`,
  `Continents`, and `Projects` are not important as data-entry sources.
- Hierarchy is still useful internally, but does not need to be exposed in the
  UI.

## Decisions made

- Site is the operational anchor. A Location is an internal/derived record and
  is not a user-facing form.
- Keep the administrative hierarchy tables for historical reporting,
  aggregation, and future map filters.
- Do not import or expose `Locations`, `Municipalities`, `Districts`, `Regions`,
  `Countries`, `Continents`, or `Projects` as forms.
- Add `site_inspections` and `site_inspection_weeds` explicitly.
- Keep site inspections as a distinct event for now.
- Allow Sites an optional PostGIS point.
- Import `SurveyWeedAgent` as weed/agent links.
- Import `SurveyControlAgents` as survey-level control-agent links unless CBC
  says otherwise.
- Store the legacy control-agent code and the legacy link identifiers.
- Use separate forms with shared components.
- Exclude `DataSource`, `DataStatus`, and `DataAccess` for now.
- Quarantine surveys with unknown years for manual review.
- Import matched photos with SurveyID, HLImageNumber, caption, and source
  metadata. Do not retain SurveyImageID.

## Issue register

| ID | Issue | Prevalence | Decision / handling | CBC input? |
|---|---|---|---:|---|
| SURV-01 | Surveys without `Year` | 7 / 1,919 (0.4%) | Quarantine; do not guess dates | Yes |
| SURV-02 | Surveys without `SiteID` | 36 / 1,919 (1.9%) | Quarantine; no rows have both year and site missing | Yes |
| SURV-03 | No exact survey date | 1,919 / 1,919 | New forms capture exact date; legacy uses year precision | No |
| SURV-04 | Bounded or non-numeric percent cover | 12 / 549 nonblank (2.2%) | Preserve raw text; parse bounded values | Maybe |
| SURV-05 | Non-numeric percent damage | 50 / 142 nonblank (35.2%) | Preserve raw text; parse or quarantine | Maybe |
| SURV-06 | Unstructured stems damaged /m² | 109 / 120 nonblank (90.8%) | Preserve raw text; parse quadrat data where clear | Maybe |
| SURV-07 | Ambiguous `Other aquatics` values | 292 nonblank | Treat as legacy coded text until decoded | Yes |
| SURV-08 | `Hyacinth measurements` is only boolean | 1,919 nonblank | Use existence of WH data; details live in WH sheets | No |
| SITE-01 | Duplicate SiteIDs | 2 IDs / 4 rows | Map through `legacy_site_refs`; may resolve one ID to multiple sites | Yes |
| SITE-02 | Missing site coordinates | 67 lat / 66 lon / 781 | Allow nullable site point; fall back to Location | No |
| SITE-03 | Missing WaterBody / RiverSystem | 492 / 680 of 781 | Allow optional fields; do not infer | No |
| SITE-04 | Missing MunicipalityID | 69 / 781 | Optional; hierarchy is internal | No |
| INSP-01 | No InspectionDate | 781 / 781 | Distinct event; nullable date for legacy | Yes |
| INSP-02 | Duplicate inspection SiteIDs | 2 IDs / 4 rows | Same resolution as SITE-01 | Yes |
| INSP-03 | Flags disagree with SiteInspectionWeeds | WH/water lettuce all false; weed 2/10 all false; azolla/parrot/salvinia match | Keep both; investigate semantics before ETL | Yes |
| INSP-04 | Weed status is boolean only | 240 true / 3,665 false | Map to present/absent; absence is explicit | Confirm |
| INSP-05 | Empty inspection weed descriptions | 3,905 / 3,905 | Keep optional notes | No |
| SWA-01 | `SurveyWeedAgent` has an optional agent per weed | 891 weed+agent; 1,273 weed-only; 1 neither; 15/19 agents used | Import weed links and agent links; preserve `swaid` | Confirm |
| SWA-02 | `SurveyControlAgents` is a separate survey-level link | 904 rows / 645 surveys; 16/19 agents used | Preserve as survey-level control-agent links; preserve link ID | Confirm |
| SWA-03 | `ControlAgents.include` is false for all 19 agents | 19 / 19 | Do not treat `include` as an exclusion flag without confirmation | Yes |
| WH-01 | WHMeasurement missing SurveyID | 12 / 113 | Quarantine | Yes |
| WH-02 | WHMeasurement missing SiteID | 17 / 113 | Quarantine or resolve from SurveyID | Yes |
| WH-03 | Dirty scars values | 53 / 69 nonblank | Preserve raw; parse clear values; quarantine rest | Maybe |
| WH-04 | Dirty mines values | 36 / 41 nonblank | Preserve raw; parse clear values; quarantine rest | Maybe |
| WH-05 | Dirty mite damage values | 26 / 28 nonblank | Preserve raw; map presence/damage where possible | Maybe |
| WH-06 | Dirty mirid damage values | 20 / 23 nonblank | Preserve raw; map presence/damage where possible | Maybe |
| WH-07 | Dirty biomass values | 3 / 4 nonblank | Treat as multi-quadrat text; normalize later | Yes |
| WH-08 | Agent columns are booleans, not counts | 113 / 113 | Schema supports presence and optional counts | Confirm |
| WH-09 | Reading table includes `Average` rows | 113 average rows among 1,243 source rows | Skip average rows; derive averages from plants | No |
| WH-10 | Plant readings use only `...1` columns | 1,130 plant rows | Import `...1` values as one plant per reading | No |
| BAR-01 | Missing ControlAgentID | 376 / 376 | Resolve from agent text/aliases; preserve raw text | Maybe |
| BAR-02 | Missing ImplementerID | 119 / 376 | Nullable; use contact text where possible | Maybe |
| BAR-03 | Missing SiteID | 1 / 376 | Quarantine that row | Yes |
| BAR-04 | Year-only release dates | 376 / 376 | Add `release_year`; leave exact date nullable | No |
| IMG-01 | Workbook references more images than present | 1,251 / 1,472 unmatched (approx.) | Import matched images; quarantine missing references | Yes |
| IMG-02 | Inconsistent HLImage format | 1,339 Windows paths; 132 caption-style | Parse basename/caption; preserve source path | No |
| IMG-03 | SurveyImageID not needed | 1,472 rows | Retain SurveyID + HLImageNumber, not SurveyImageID | No |
| REF-01 | Weed names mix common/scientific names | 85 rows; 5 `ex-`; one `None` | Add aliases; exclude placeholders from selectable taxa | Yes |
| REF-02 | Control-agent aliases/strains | 19 agents; `Peru`, `Brazil`, `sp.`, `spp` | Add codes and aliases; resolve carefully | Yes |
| REF-03 | SiteID conflicts | 2 IDs / 4 site rows | Split into canonical sites; map surveys manually where needed | Yes |
| REF-04 | Source metadata codes | DataSource/Status/Access 1/2/9 | Exclude for now | No |
| PROJ-01 | Projects/Areas sheets empty | 0 data rows | Ignore for now | No |

## ETL quarantine expectations

The SQL workbook import quarantines rows it cannot map safely rather than
guessing:

- Sites: 777 importable; 4 rows quarantined for duplicate site IDs.
- Surveys: 1,867 importable; 45 unknown site IDs and 7 rows without a usable
  date/year are quarantined.
- SurveyWeedAgent: 2,093 importable; 72 rows reference a quarantined survey.
- SurveyControlAgents: 860 importable; 44 rows reference a quarantined survey.
- SiteInspections: 777 importable; 4 rows reference a quarantined site.
- SiteInspectionWeeds: 3,885 importable; 20 rows reference a quarantined
  inspection.

These counts are computed from the current `data/CBCDPv25.xlsx` and should be
treated as reconciliation hints, not fixed production numbers.

## Specific site conflicts

### `S32E027CD-03-01`

- “Enoch Sontonga Bridge, Upper reaches Buffalo River”
  - `OldSiteID = S32E027C07-02`
  - coordinates: `-32.93811, 27.46631`
- “Yellowoods River, Laing Dam”
  - `OldSiteID = S32E027C07-01`
  - coordinates: `-32.93434, 27.47300`

### `S22E031AD-01-01`

- “Dakamila and Nhlangaluwe Pans, Limpopo River floodplain”
  - `OldSiteID = S22E031A01-02`
  - coordinates: `-22.38333, 31.26667`
- “Pafuri pans”
  - `OldSiteID = S22E031A01-01`
  - coordinates: `-22.372, 31.254`
  - comments: “wrong coordinates”

Both IDs also appear twice in `SiteInspections`. Surveys retain only `SiteID`,
not `OldSiteID`, so some assignments will require manual/CBC review.

## Schema implications

- `site_inspections` header table; `site_inspection_weeds` with
  `present` / `absent` / `not_recorded` status.
- `attachments.site_inspection_id` permits photos on site inspections.
- `plant_observations.plant_number` identifies detailed WH plant readings.
- Optional `sites.coordinates`.
- Site fields: `water_body`, `river_system`, `legacy_province`,
  `legacy_country_id`, `legacy_region_id`, `legacy_municipality_id`, `qdgc`,
  `contact_text`, `comments`, `legacy_metadata`.
- Location fields: `latitude_width`, `longitude_width`, `altitude`,
  `amplitude`, map/QDGC metadata, `legacy_metadata`. These are internal; the
  Locations sheet is not a form source.
- `site_surveys.data_capturer` and `legacy_site_id`.
- `coverage_estimates.raw_value`, nullable numeric value.
- `weed_survey_agents` with `legacy_swaid`.
- `site_survey_agents` with `legacy_link_id`.
- `agents.code` and `agents.legacy_control_agent_id`.
- `agent_releases.release_year`, `contact_name`, `legacy_agent_text`.
- Per-plant scars, mines, mite/mirid damage, raw damage notes.
- `wh_surveys.notes`; `wh_quadrat_observations.quadrat_number`.
- Agent presence booleans and pathogen names.
- `stored_files.caption`, `source_path`; `attachments.legacy_image_number`.
- `survey_protocols`; weed/agent protocol references; weed/agent aliases.

## Hierarchy decision

Keep the hierarchy internally, but do not expose it as data entry.

The Site record carries enough locality information to operate: name,
coordinates, province, country/region/municipality codes, QDGC, water body, and
river system. The Location and administrative-unit tables remain useful for
historical boundaries, reporting, aggregation, and future filters. They should
be populated from Site data or from a controlled boundary source, not from a
user-maintained hierarchy form.

The `Locations`, `Municipalities`, `Districts`, `Regions`, `Countries`,
`Continents`, and `Projects` sheets can be ignored as import sources without
losing the operational data. If we later need official boundary names or
geometries, they can be imported as internal reference data.

## Form design

Separate forms with shared components:

1. Site inspection — implemented.
2. Survey weeds and agents — implemented, including survey-level agents.
3. Water hyacinth survey — implemented with quadrats, plant readings, and agent observations.
4. Agent release — implemented with implementer and rearing-institute reference data.
5. Site administration — implemented for create/edit; site/locality only, no hierarchy form.

Photo attachments are supported on surveys, site inspections, and agent releases.

## Species/protocol rule

A species is not just a name. Model a taxon plus a survey/observation protocol
plus aliases. New species may reuse an existing protocol; a new protocol
requires new form work.

## Questions for CBC

- In `SurveyWeedAgent`, does a blank `ControlAgentID` mean “weed present, agent
  not recorded”, or “no agent observed”?
- Should `SurveyControlAgents` be shown as a separate survey-level list, or is
  it redundant with `SurveyWeedAgent` for the new UI?
- Are the weed flags on `Sites`/`SiteInspections` authoritative, or should the
  UI use `SiteInspectionWeeds` as the source of truth?
- Should new site inspections require a date, given that every historic
  inspection has a blank date?
