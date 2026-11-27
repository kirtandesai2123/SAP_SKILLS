const express = require('express');
const multer = require('multer');
const path = require('path');
const { parseAndNormalizeFile } = require('./parser');

const app = express();
const upload = multer({ storage: multer.memoryStorage() });

const PORT = process.env.PORT || 8080;
const SAP_SERVICE_NAME = process.env.SAP_SERVICE_NAME || 'API_PRODUCT_SRV';
const SAP_ENTITY_SET = process.env.SAP_ENTITY_SET || 'A_Product';
const SAP_KEY_FIELD = process.env.SAP_KEY_FIELD || 'Product';
const S4HANA_HOST = process.env.S4HANA_HOST || '';
const S4HANA_CLIENT = process.env.S4HANA_CLIENT || '800';
const S4HANA_USER = process.env.S4HANA_USER || '';
const S4HANA_PASSWORD = process.env.S4HANA_PASSWORD || '';

app.use(express.json({ limit: '5mb' }));
app.use(express.static(path.join(__dirname, 'public')));

function assertSapConfigured() {
  if (!S4HANA_HOST || S4HANA_HOST.includes('<') || !S4HANA_USER || !S4HANA_PASSWORD) {
    throw new Error(
      'S/4HANA connection not configured. Set S4HANA_HOST, S4HANA_USER, and S4HANA_PASSWORD environment variables.'
    );
  }
}

async function executeSapHandshake(s4Host, s4User, s4Pass, serviceName, sapClient) {
  const serviceBaseUrl = `${s4Host.replace(/\/$/, '')}/sap/opu/odata/sap/${serviceName}/`;
  const authHeader = 'Basic ' + Buffer.from(`${s4User}:${s4Pass}`).toString('base64');

  const handshakeRes = await fetch(`${serviceBaseUrl}?sap-client=${encodeURIComponent(sapClient)}`, {
    method: 'GET',
    headers: {
      'Authorization': authHeader,
      'x-csrf-token': 'fetch',
      'sap-client': sapClient,
      'Accept': 'application/json'
    }
  });

  const csrfToken = handshakeRes.headers.get('x-csrf-token');
  const rawCookies = handshakeRes.headers.getSetCookie
    ? handshakeRes.headers.getSetCookie()
    : [handshakeRes.headers.get('set-cookie')].filter(Boolean);
  const cookieHeader = rawCookies.map((c) => c.split(';')[0]).join('; ');

  if (!csrfToken) {
    throw new Error(`Failed to retrieve x-csrf-token. HTTP ${handshakeRes.status}`);
  }

  return { csrfToken, cookieHeader, authHeader, serviceBaseUrl, sapClient };
}

function buildPatchBody(payload) {
  // API_PRODUCT_SRV treats Product, ProductType, and IndustrySector as creation-only on A_Product
  const { Product, ProductType, IndustrySector, ...updatable } = payload;
  return updatable;
}

async function pushRecordToSap(payload, session, entitySet, keyField) {
  const clientParam = `?sap-client=${encodeURIComponent(session.sapClient)}`;
  const postUrl = `${session.serviceBaseUrl}${entitySet}${clientParam}`;

  const postRes = await fetch(postUrl, {
    method: 'POST',
    headers: {
      'Authorization': session.authHeader,
      'x-csrf-token': session.csrfToken,
      'Cookie': session.cookieHeader,
      'sap-client': session.sapClient,
      'Content-Type': 'application/json',
      'Accept': 'application/json'
    },
    body: JSON.stringify(payload)
  });

  if (postRes.status === 201) {
    const json = await postRes.json();
    return { status: 201, action: 'CREATED', recordId: json.d?.[keyField] || payload[keyField] };
  }

  const errText = await postRes.text();
  const isDuplicate =
    postRes.status === 400 &&
    (/already exists/i.test(errText) || /already in use/i.test(errText));

  if (isDuplicate) {
    const encodedKey = encodeURIComponent(payload[keyField]);
    const patchUrl = `${session.serviceBaseUrl}${entitySet}('${encodedKey}')${clientParam}`;
    const patchRes = await fetch(patchUrl, {
      method: 'PATCH',
      headers: {
        'Authorization': session.authHeader,
        'x-csrf-token': session.csrfToken,
        'Cookie': session.cookieHeader,
        'sap-client': session.sapClient,
        'Content-Type': 'application/json',
        'Accept': 'application/json'
      },
      body: JSON.stringify(buildPatchBody(payload))
    });

    if (patchRes.ok || patchRes.status === 204) {
      return { status: 200, action: 'UPDATED', recordId: payload[keyField] };
    }
    const patchErr = await patchRes.text();
    throw new Error(`SAP PATCH Error [${patchRes.status}]: ${patchErr}`);
  }

  throw new Error(`SAP Error [${postRes.status}]: ${errText}`);
}

app.get('/health', (_req, res) => {
  res.json({
    status: 'ok',
    system: 's4h jaydeep',
    service: SAP_SERVICE_NAME,
    entitySet: SAP_ENTITY_SET,
    targetHost: S4HANA_HOST || 'unconfigured',
    client: S4HANA_CLIENT
  });
});

app.post('/api/parse', upload.single('file'), (req, res) => {
  try {
    if (!req.file) {
      return res.status(400).json({ error: 'No file uploaded in multipart field "file".' });
    }
    const rows = parseAndNormalizeFile(req.file.buffer);
    res.json({ count: rows.length, rows });
  } catch (err) {
    res.status(400).json({ error: err.message });
  }
});

app.post('/api/post-record', async (req, res) => {
  try {
    assertSapConfigured();
    const payload = req.body?.payload;
    if (!payload || !payload[SAP_KEY_FIELD]) {
      return res.status(400).json({ error: `Missing payload or key field "${SAP_KEY_FIELD}".` });
    }
    const session = await executeSapHandshake(
      S4HANA_HOST,
      S4HANA_USER,
      S4HANA_PASSWORD,
      SAP_SERVICE_NAME,
      S4HANA_CLIENT
    );
    const result = await pushRecordToSap(payload, session, SAP_ENTITY_SET, SAP_KEY_FIELD);
    res.status(result.status).json(result);
  } catch (err) {
    res.status(502).json({ error: err.message });
  }
});

app.get('/api/sap-records', async (_req, res) => {
  try {
    assertSapConfigured();
    const authHeader = 'Basic ' + Buffer.from(`${S4HANA_USER}:${S4HANA_PASSWORD}`).toString('base64');
    const selectFields = [
      'Product',
      'ProductType',
      'IndustrySector',
      'BaseUnit',
      'ProductGroup',
      'ProductOldID',
      'GrossWeight',
      'NetWeight',
      'WeightUnit',
      'Division',
      'ProductHierarchy'
    ].join(',');

    const url =
      `${S4HANA_HOST.replace(/\/$/, '')}/sap/opu/odata/sap/${SAP_SERVICE_NAME}/${SAP_ENTITY_SET}` +
      `?$select=${selectFields}&$top=50&$format=json&sap-client=${encodeURIComponent(S4HANA_CLIENT)}`;

    const sapRes = await fetch(url, {
      method: 'GET',
      headers: {
        'Authorization': authHeader,
        'sap-client': S4HANA_CLIENT,
        'Accept': 'application/json'
      }
    });

    if (!sapRes.ok) {
      const txt = await sapRes.text();
      return res.status(sapRes.status).json({ error: txt });
    }

    const json = await sapRes.json();
    const records = json.d?.results || json.value || [];
    res.json({ count: records.length, records });
  } catch (err) {
    res.status(502).json({ error: err.message });
  }
});

if (require.main === module) {
  app.listen(PORT, () => {
    console.log(`Material Ingestion Service listening on port ${PORT} -> ${SAP_SERVICE_NAME}/${SAP_ENTITY_SET}`);
  });
}

module.exports = { app, executeSapHandshake, pushRecordToSap, buildPatchBody };
