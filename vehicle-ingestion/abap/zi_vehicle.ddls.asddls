@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'Vehicle Data Definition Root View'
define root view entity ZI_VEHICLE
  as select from zvehicle
{
  key model_name      as ModelName,
      mpg             as Mpg,
      cyl             as Cyl,
      disp            as Disp,
      hp              as Hp,
      drat            as Drat,
      wt              as Wt,
      qsec            as Qsec,
      vs              as Vs,
      am              as Am,
      gear            as Gear,
      carb            as Carb,

      @Semantics.user.createdBy: true
      created_by      as CreatedBy,
      @Semantics.systemDateTime.createdAt: true
      created_at      as CreatedAt,
      @Semantics.user.lastChangedBy: true
      last_changed_by as LastChangedBy,
      @Semantics.systemDateTime.lastChangedAt: true
      last_changed_at as LastChangedAt
}
