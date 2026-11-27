const test = require('node:test');
const assert = require('node:assert/strict');
const { parseAndNormalizeFile } = require('../parser');

test('parses unnamed first column and preserves 3-decimal wt', () => {
  const sampleCsv = [
    '"","mpg","cyl","disp","hp","drat","wt","qsec","vs","am","gear","carb"',
    '"Mazda RX4",21,6,160,110,3.9,2.62,16.46,0,1,4,4',
    '"Lincoln Continental",10.4,8,460,215,3,5.424,17.82,0,0,3,4'
  ].join('\n');

  const rows = parseAndNormalizeFile(Buffer.from(sampleCsv, 'utf8'));
  assert.equal(rows.length, 2);
  assert.deepEqual(rows[0], {
    ModelName: 'Mazda RX4',
    Mpg: '21.00',
    Cyl: 6,
    Disp: '160.00',
    Hp: 110,
    Drat: '3.90',
    Wt: '2.620',
    Qsec: '16.46',
    Vs: 0,
    Am: 1,
    Gear: 4,
    Carb: 4
  });
  assert.equal(rows[1].ModelName, 'Lincoln Continental');
  assert.equal(rows[1].Wt, '5.424');
});

test('truncates ModelName to ABAP abap.char(50) boundary', () => {
  const longName = 'X'.repeat(80);
  const csv = `"","mpg"\n"${longName}",15.5\n`;
  const [row] = parseAndNormalizeFile(Buffer.from(csv, 'utf8'));
  assert.equal(row.ModelName.length, 50);
  assert.equal(row.Mpg, '15.50');
});
