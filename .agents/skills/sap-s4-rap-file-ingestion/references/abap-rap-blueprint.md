# Phase 1: SAP S/4HANA ABAP RAP Backend Blueprint

Reference: `SAP-SKILL-RAP-CF-INGEST` (Target: SAP S/4HANA 2020+ On-Premise / PCE / S/4HANA Cloud Private Edition).

## Naming Convention

Replace `<ENTITY>` with the singular uppercase business object name derived from the input file (e.g. `CATALOG`, `VEHICLE`, `DEVICE`), and `<EntitySet>` with the PascalCase entity set name exposed in OData (e.g. `Catalog`, `Vehicle`).

| Artifact | Naming Pattern | Example |
| :--- | :--- | :--- |
| Transparent Database Table | `Z<ENTITY>` | `ZCATALOG` |
| Root CDS View Entity | `ZI_<ENTITY>` | `ZI_CATALOG` |
| Managed Behavior Definition | `ZI_<ENTITY>` | `ZI_CATALOG` |
| Service Definition | `ZUI_<ENTITY>` | `ZUI_CATALOG` |
| Published OData V2 Service Binding | `ZUI_<ENTITY>_O2` | `ZUI_CATALOG_O2` |

---

## When to Use Custom RAP Persistence vs. Standard SAP APIs

Use custom RAP persistence for non-standard master data, custom catalogs, legacy extracts, operational logs, or industry extensions where:
- **100% 1:1 schema match** is required without ERP 40-char title/description truncation.
- **External keys** from the flat file must be preserved verbatim as SAP primary keys.
- **Zero side-effects** on core ERP posting rules, plant assignments, or valuation classes are desired.

Use standard APIs (e.g. `API_PRODUCT_SRV`, `API_BUSINESS_PARTNER`, `API_SALES_ORDER_SRV`) for core ERP entities (`MARA`, `BUT000`, `VBAK`).

---

## Step 1: Transparent Database Table (`Z<ENTITY>`)

Create in ABAP Development Tools (ADT). Always include `client`, the business primary key (`item_id` or mapped key column), 1:1 payload columns sized to the source file, and the 4 standard SAP audit fields:

```abap
@EndUserText.label : '<Entity> Master Persistence Table'
@AbapCatalog.enhancement.category : #NOT_EXTENSIBLE
@AbapCatalog.tableCategory : #TRANSPARENT
@AbapCatalog.deliveryClass : #A
@AbapCatalog.dataMaintenance : #RESTRICTED
define table z<entity> {
  key client          : abap.clnt not null;
  key item_id         : abap.char(30) not null;
  item_name           : abap.char(100);
  category            : abap.char(50);
  numeric_value       : abap.dec(13,2);
  status_code         : abap.char(20);
  reference_url       : abap.char(255);
  media_path          : abap.char(255);
  description_txt     : abap.string(0);
  created_by          : abp_creation_user;
  created_at          : abp_creation_tstmpl;
  last_changed_by     : abp_lastchange_user;
  last_changed_at     : abp_lastchange_tstmpl;
}
```

---

## Step 2: CDS Root View Entity (`ZI_<ENTITY>`)

```abap
@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: '<Entity> Data Definition Root View'
define root view entity ZI_<ENTITY>
  as select from z<entity>
{
  key item_id         as ItemId,
      item_name       as ItemName,
      category        as Category,
      numeric_value   as NumericValue,
      status_code     as StatusCode,
      reference_url   as ReferenceUrl,
      media_path      as MediaPath,
      description_txt as DescriptionTxt,

      @Semantics.user.createdBy: true
      created_by      as CreatedBy,
      @Semantics.systemDateTime.createdAt: true
      created_at      as CreatedAt,
      @Semantics.user.lastChangedBy: true
      last_changed_by as LastChangedBy,
      @Semantics.systemDateTime.lastChangedAt: true
      last_changed_at as LastChangedAt
}
```

---

## Step 3: Managed Behavior Definition (`ZI_<ENTITY>`)

```abap
managed;

define behavior for ZI_<ENTITY> alias <EntityAlias>
persistent table z<entity>
lock master
{
  create;
  update;
  delete;

  field ( mandatory ) ItemId, ItemName;
  field ( readonly ) CreatedBy, CreatedAt, LastChangedBy, LastChangedAt;

  mapping for z<entity>
  {
    ItemId         = item_id;
    ItemName       = item_name;
    Category       = category;
    NumericValue   = numeric_value;
    StatusCode     = status_code;
    ReferenceUrl   = reference_url;
    MediaPath      = media_path;
    DescriptionTxt = description_txt;
    CreatedBy      = created_by;
    CreatedAt      = created_at;
    LastChangedBy  = last_changed_by;
    LastChangedAt  = last_changed_at;
  }
}
```

---

## Step 4: Business Service Definition (`ZUI_<ENTITY>`)

```abap
@EndUserText.label: 'Service Definition for <Entity> Integration'
define service ZUI_<ENTITY> {
  expose ZI_<ENTITY> as <EntitySet>;
}
```

---

## Step 5: Service Binding (`ZUI_<ENTITY>_O2`)

1. Create a Service Binding in ADT with **Binding Type**: `OData V2 - Web API` (or `OData V4 - Web API` if V4 was chosen in intake Step 2).
2. Activate and click **Publish** in ADT to register the Gateway service and activate the ICF communication node.
3. Verify endpoints:
   - Ingestion Endpoint: `https://<s4hana-host>:<port>/sap/opu/odata/sap/ZUI_<ENTITY>_O2/<EntitySet>`
   - EDM Metadata: `https://<s4hana-host>:<port>/sap/opu/odata/sap/ZUI_<ENTITY>_O2/$metadata`
