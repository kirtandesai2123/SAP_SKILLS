const { parse } = require('csv-parse/sync');

function cleanStr(val, maxLen) {
  return String(val ?? '')
    .trim()
    .replace(/\r?\n|\r/g, ' ')
    .substring(0, maxLen);
}

function toWeightDecimal(val) {
  const num = parseFloat(val);
  return (Number.isFinite(num) ? num : 0).toFixed(3);
}

/**
 * Parse flat-file CSV/TSV buffer and map MARA-style columns 1:1
 * to SAP S/4HANA API_PRODUCT_SRV (A_Product) OData V2 JSON properties.
 */
function parseAndNormalizeFile(fileBuffer) {
  const content = fileBuffer.toString('latin1');
  const records = parse(content, {
    columns: true,
    skip_empty_lines: true,
    relax_quotes: true,
    relax_column_count: true
  });

  return records.map((row) => ({
    Product: cleanStr(row.MATNR ?? row.Product, 40),
    ProductType: cleanStr(row.MTART ?? row.ProductType, 4),
    IndustrySector: cleanStr(row.MBRSH ?? row.IndustrySector, 1),
    BaseUnit: cleanStr(row.MEINS ?? row.BaseUnit, 3),
    ProductGroup: cleanStr(row.MATKL ?? row.ProductGroup, 9),
    ProductOldID: cleanStr(row.BISMT ?? row.ProductOldID, 40),
    GrossWeight: toWeightDecimal(row.BRGEW ?? row.GrossWeight),
    NetWeight: toWeightDecimal(row.NTGEW ?? row.NetWeight),
    WeightUnit: cleanStr(row.GEWEI ?? row.WeightUnit, 3),
    Division: cleanStr(row.SPART ?? row.Division, 2),
    ProductHierarchy: cleanStr(row.PRDHA ?? row.ProductHierarchy, 18)
  }));
}

module.exports = { parseAndNormalizeFile };
