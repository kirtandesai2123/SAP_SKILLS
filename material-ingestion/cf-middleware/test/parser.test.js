const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { parseAndNormalizeFile } = require('../parser');
const { buildPatchBody } = require('../server');

test('maps sample-materials.csv to API_PRODUCT_SRV A_Product payloads preserving leading zeros', () => {
  const csvBuf = fs.readFileSync(path.join(__dirname, '..', 'sample-materials.csv'));
  const rows = parseAndNormalizeFile(csvBuf);

  assert.equal(rows.length, 5);
  assert.deepEqual(rows[0], {
    Product: 'MAT-100001',
    ProductType: 'FERT',
    IndustrySector: 'M',
    BaseUnit: 'EA',
    ProductGroup: 'L001',
    ProductOldID: 'OLD-1001',
    GrossWeight: '12.500',
    NetWeight: '11.200',
    WeightUnit: 'KG',
    Division: '00',
    ProductHierarchy: '0010000100'
  });

  assert.equal(rows[2].Division, '01');
  assert.equal(rows[4].GrossWeight, '0.450');
  assert.equal(rows[4].ProductHierarchy, '0040000100');
});

test('buildPatchBody omits immutable creation-only keys for A_Product PATCH', () => {
  const patchBody = buildPatchBody({
    Product: 'MAT-100001',
    ProductType: 'FERT',
    IndustrySector: 'M',
    BaseUnit: 'EA',
    ProductGroup: 'L001'
  });
  assert.deepEqual(patchBody, {
    BaseUnit: 'EA',
    ProductGroup: 'L001'
  });
});
