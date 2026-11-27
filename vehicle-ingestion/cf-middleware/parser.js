const { parse } = require('csv-parse/sync');

function toDecimalString(val, decimals) {
  const num = parseFloat(val);
  return (Number.isFinite(num) ? num : 0).toFixed(decimals);
}

function toInt(val) {
  const num = parseInt(val, 10);
  return Number.isFinite(num) ? num : 0;
}

/**
 * Parse CSV/TSV buffer (UTF-8 / Latin-1 / CP1252) and normalize rows 1:1
 * against the ZVEHICLE / ZI_VEHICLE SAP RAP schema.
 */
function parseAndNormalizeFile(fileBuffer) {
  const content = fileBuffer.toString('latin1');
  const records = parse(content, {
    columns: true,
    skip_empty_lines: true,
    relax_quotes: true,
    relax_column_count: true
  });

  return records.map((row, index) => {
    const rawModel =
      row[''] ??
      row.model_name ??
      row.ModelName ??
      row.model ??
      row.name ??
      String(index + 1);

    return {
      ModelName: String(rawModel).trim().replace(/\r?\n|\r/g, ' ').substring(0, 50),
      Mpg: toDecimalString(row.mpg ?? row.Mpg, 2),
      Cyl: toInt(row.cyl ?? row.Cyl),
      Disp: toDecimalString(row.disp ?? row.Disp, 2),
      Hp: toInt(row.hp ?? row.Hp),
      Drat: toDecimalString(row.drat ?? row.Drat, 2),
      Wt: toDecimalString(row.wt ?? row.Wt, 3),
      Qsec: toDecimalString(row.qsec ?? row.Qsec, 2),
      Vs: toInt(row.vs ?? row.Vs),
      Am: toInt(row.am ?? row.Am),
      Gear: toInt(row.gear ?? row.Gear),
      Carb: toInt(row.carb ?? row.Carb)
    };
  });
}

module.exports = { parseAndNormalizeFile };
