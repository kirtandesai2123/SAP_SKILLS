@EndUserText.label : 'Vehicle Master Persistence Table'
@AbapCatalog.enhancement.category : #NOT_EXTENSIBLE
@AbapCatalog.tableCategory : #TRANSPARENT
@AbapCatalog.deliveryClass : #A
@AbapCatalog.dataMaintenance : #RESTRICTED
define table zvehicle {
  key client          : abap.clnt not null;
  key model_name      : abap.char(50) not null;
  mpg                 : abap.dec(13,2);
  cyl                 : abap.int4;
  disp                : abap.dec(13,2);
  hp                  : abap.int4;
  drat                : abap.dec(13,2);
  wt                  : abap.dec(13,3);
  qsec                : abap.dec(13,2);
  vs                  : abap.int4;
  am                  : abap.int4;
  gear                : abap.int4;
  carb                : abap.int4;
  created_by          : abp_creation_user;
  created_at          : abp_creation_tstmpl;
  last_changed_by     : abp_lastchange_user;
  last_changed_at     : abp_lastchange_tstmpl;
}
