# ABAP RAP Deployment Guide (`s4h jaydeep` — Client `800`)

## 1. Create & Activate Objects in ADT
1. Connect Eclipse ABAP Development Tools (ADT) to **`s4h jaydeep`** (Client `800`).
2. Create and activate in order:
   1. Transparent Table: `ZVEHICLE` ([zvehicle.tabl.abap](./zvehicle.tabl.abap))
   2. Root CDS View Entity: `ZI_VEHICLE` ([zi_vehicle.ddls.asddls](./zi_vehicle.ddls.asddls))
   3. Behavior Definition: `ZI_VEHICLE` ([zi_vehicle.bdef.asbdef](./zi_vehicle.bdef.asbdef))
   4. Service Definition: `ZUI_VEHICLE` ([zui_vehicle.srvd.srvdsrv](./zui_vehicle.srvd.srvdsrv))
3. Create Service Binding **`ZUI_VEHICLE_O2`**:
   - **Binding Type**: `OData V2 - Web API`
   - **Service Definition**: `ZUI_VEHICLE`
   - Activate and click **Publish** to register the Gateway service and activate the ICF node.

## 2. Activated Endpoints
- **EntitySet**: `https://<s4h-jaydeep-host>:<port>/sap/opu/odata/sap/ZUI_VEHICLE_O2/Vehicle`
- **Metadata**: `https://<s4h-jaydeep-host>:<port>/sap/opu/odata/sap/ZUI_VEHICLE_O2/$metadata`

## 3. Verification (`s4h jaydeep`)
- **CLI Read Check**:
  ```bash
  curl -k -s "https://<s4h-jaydeep-host>:<port>/sap/opu/odata/sap/ZUI_VEHICLE_O2/Vehicle?\$top=3&\$format=json&sap-client=800" \
    -H "Authorization: Basic $(echo -n 'INTEGRATION_USER:<password>' | base64)"
  ```
- **SAP GUI**:
  - Log into client `800` -> `SE16N` -> enter `ZVEHICLE` -> press `F8` to inspect persisted records and `created_at` / `last_changed_at` timestamps.
  - Check `/IWFND/ERROR_LOG` for Gateway error traces if any call fails.

## 4. Production Readiness
- Assign a minimal `SU01` role for `ZUI_VEHICLE_O2` to `INTEGRATION_USER` (never `SAP_ALL`).
- For production BTP deployments, configure BTP Destination **`S4H_JAYDEEP_ODATA`** via Cloud Connector and set `NODE_TLS_REJECT_UNAUTHORIZED=1`.
