/**
 * CentMoney: the one money core (Decision 057). Plain script that works in
 * the browser (window.CentMoney), Deno (globalThis.CentMoney), and Node
 * (require). Amounts are signed integer minor units: negative left the
 * account. Never floats.
 */
(function (root) {
  'use strict';

  // "12.34", "-1,234.5", "$7" -> integer cents. Throws on anything else.
  function toMinor(text) {
    const s = String(text).trim().replace(/[$,\s]/g, '');
    const m = /^(-|\+)?(\d+)(?:\.(\d{0,2}))?$/.exec(s);
    if (!m) throw new Error('Not an amount: ' + text);
    const minor = Number(m[2]) * 100 + Number((m[3] || '').padEnd(2, '0'));
    if (!Number.isSafeInteger(minor)) throw new Error('Amount too large: ' + text);
    return m[1] === '-' ? -minor : minor;
  }

  function formatMinor(minor, currency) {
    const sign = minor < 0 ? '-' : '';
    const abs = Math.abs(minor);
    const whole = Math.floor(abs / 100).toLocaleString('en-US');
    const cents = String(abs % 100).padStart(2, '0');
    const symbol = (currency || 'USD') === 'USD' ? '$' : (currency + ' ');
    // Every amount is kept in hundredths; a currency with no cents is shown without them.
    return sign + symbol + whole + (NO_CENTS.has(currency) && cents === '00' ? '' : '.' + cents);
  }
  const NO_CENTS = new Set(['JPY', 'KRW', 'VND', 'CLP', 'ISK', 'PYG', 'UGX', 'RWF', 'XAF', 'XOF', 'XPF']);

  // RFC 4180 CSV: quoted fields, doubled quotes, CRLF or LF.
  function parseCsv(text, delimiter) {
    const comma = delimiter || ',';
    const rows = [];
    let row = [], field = '', i = 0, quoted = false;
    const s = String(text).replace(/^\ufeff/, '');
    while (i < s.length) {
      const c = s[i];
      if (quoted) {
        if (c === '"' && s[i + 1] === '"') { field += '"'; i += 2; continue; }
        if (c === '"') { quoted = false; i++; continue; }
        field += c; i++; continue;
      }
      if (c === '"') { quoted = true; i++; continue; }
      if (c === comma) { row.push(field); field = ''; i++; continue; }
      if (c === '\r') { i++; continue; }
      if (c === '\n') { row.push(field); rows.push(row); row = []; field = ''; i++; continue; }
      field += c; i++;
    }
    if (field !== '' || row.length) { row.push(field); rows.push(row); }
    return rows.filter(r => r.some(f => f.trim() !== ''));
  }

  // MM/DD/YYYY -> YYYY-MM-DD
  function isoDate(text) {
    const m = /^(\d{1,2})\/(\d{1,2})\/(\d{4})$/.exec(String(text).trim());
    if (!m) throw new Error('Not a date: ' + text);
    return m[3] + '-' + m[1].padStart(2, '0') + '-' + m[2].padStart(2, '0');
  }

  async function sha256Hex(text) {
    const bytes = new TextEncoder().encode(text);
    const digest = await crypto.subtle.digest('SHA-256', bytes);
    return Array.from(new Uint8Array(digest)).map(b => b.toString(16).padStart(2, '0')).join('');
  }

  const APPLE_CARD_COLUMNS = ['Transaction Date', 'Clearing Date', 'Description', 'Merchant',
    'Category', 'Type', 'Amount (USD)'];

  /**
   * Apple Card CSV export (Wallet or card.apple.com) -> normalized rows.
   * In the export, purchases are positive and payments/credits negative;
   * CentMemo flips that so spending is negative. The export has no
   * transaction IDs, so source_id is a hash of the row's facts plus its
   * occurrence among identical rows in the same file (Decision 057).
   */
  async function parseAppleCardCsv(text) {
    const rows = parseCsv(text);
    if (!rows.length) throw new Error('The file is empty.');
    const header = rows[0].map(h => h.trim());
    const col = {};
    for (const name of APPLE_CARD_COLUMNS) {
      const idx = header.indexOf(name);
      if (idx < 0) throw new Error('This is not an Apple Card export: no "' + name + '" column.');
      col[name] = idx;
    }
    const seen = new Map();
    const out = [];
    for (let r = 1; r < rows.length; r++) {
      const f = rows[r];
      const get = (name) => (f[col[name]] || '').trim();
      const txn_date = isoDate(get('Transaction Date'));
      const clearing = get('Clearing Date');
      const exportAmount = toMinor(get('Amount (USD)'));
      const row = {
        source: 'csv',
        txn_date,
        posted_date: clearing ? isoDate(clearing) : null,
        amount_minor: -exportAmount,
        currency: 'USD',
        description: get('Description').slice(0, 500),
        merchant: get('Merchant').slice(0, 200),
        category: get('Category').slice(0, 80),
        txn_type: get('Type').slice(0, 40),
        status: clearing ? 'booked' : 'pending',
      };
      const key = [row.txn_date, exportAmount, row.description, row.merchant, row.txn_type].join('|');
      const n = seen.get(key) || 0;
      seen.set(key, n + 1);
      row.source_id = 'applecard:' + (await sha256Hex(key)).slice(0, 32) + ':' + n;
      out.push(row);
    }
    return out;
  }

  // ---- Other sources (S1/S2): Venmo, PayPal, Cash App statement CSVs. Formats and
  // traps: docs/research/p2p-csv-export-paths.md. Each row keeps the person's note
  // in `description`, and the other party (or the store) as `merchant`.

  // "- $65.00", "+ $10.00", "-$2.90", "($2.90)", "-6.99", "1,234.50" -> cents.
  function looseMinor(text) {
    let s = String(text || '').trim();
    if (!s) throw new Error('Not an amount: (empty)');
    const paren = /^\(.*\)$/.test(s);
    s = s.replace(/[()\s$,]/g, '');
    const neg = paren || s.startsWith('-');
    const n = toMinor(s.replace(/^[+-]/, ''));
    return neg ? -n : n;
  }
  function headerIndex(rows, must) {
    const i = rows.findIndex((r) => must.every((m) => r.some((c) => c.trim() === m)));
    if (i < 0) throw new Error('Not a recognized export: no "' + must.join('", "') + '" columns.');
    const col = {};
    rows[i].forEach((c, k) => { const t = c.trim(); if (t && !(t in col)) col[t] = k; });
    return { i, col };
  }
  const cell = (r, col, name) => (col[name] == null ? '' : String(r[col[name]] || '').trim());

  function parseVenmoCsv(text) {
    const rows = parseCsv(text);
    const { i, col } = headerIndex(rows, ['ID', 'Datetime', 'Amount (total)']);
    const out = [];
    for (const r of rows.slice(i + 1)) {
      const id = cell(r, col, 'ID');
      if (!/^\d{6,}$/.test(id)) continue;  // title, balance, and disclaimer rows have no ID
      const amount = looseMinor(cell(r, col, 'Amount (total)'));
      const status = cell(r, col, 'Status');
      out.push({
        source: 'csv', source_id: 'venmo:' + id,
        txn_date: cell(r, col, 'Datetime').slice(0, 10), posted_date: null,
        amount_minor: amount, currency: 'USD',
        description: cell(r, col, 'Note').slice(0, 500),
        merchant: (amount < 0 ? cell(r, col, 'To') : cell(r, col, 'From')).slice(0, 200),
        category: '', txn_type: cell(r, col, 'Type').slice(0, 40),
        status: /^(complete|completed)$/i.test(status) ? 'booked' : 'pending',
      });
    }
    return out;
  }

  // PayPal writes dates and amounts the way the account's own country does. The order is read
  // from the file; one with only dollars in it is a US report when its dates don't say.
  function payPalOrder(text) {
    const rows = parseCsv(text);
    const { i, col } = headerIndex(rows, ['Date', 'Gross', 'Transaction ID']);
    const body = rows.slice(i + 1).filter((r) => cell(r, col, 'Transaction ID'));
    return dateOrder(body.map((r) => cell(r, col, 'Date'))) || (body.every((r) => (cell(r, col, 'Currency') || 'USD') === 'USD') ? 'mdy' : null);
  }
  function parsePayPalCsv(text, order) {
    const rows = parseCsv(text);
    const { i, col } = headerIndex(rows, ['Date', 'Gross', 'Transaction ID']);
    const by = order || payPalOrder(text) || 'mdy';
    const out = [];
    for (const r of rows.slice(i + 1)) {
      const id = cell(r, col, 'Transaction ID');
      if (!id || /^memo$/i.test(cell(r, col, 'Balance Impact'))) continue;  // holds move no money
      const status = cell(r, col, 'Status');
      out.push({
        source: 'csv', source_id: 'paypal:' + id,
        txn_date: bankDate(cell(r, col, 'Date'), by), posted_date: null,
        amount_minor: bankAmount(cell(r, col, 'Gross')), currency: cell(r, col, 'Currency') || 'USD',
        description: (cell(r, col, 'Note') || cell(r, col, 'Subject') || cell(r, col, 'Item Title')).slice(0, 500),
        merchant: cell(r, col, 'Name').slice(0, 200),
        category: '', txn_type: cell(r, col, 'Type').slice(0, 40),
        status: /^completed$/i.test(status) ? 'booked' : 'pending',
      });
    }
    return out;
  }

  function parseCashAppCsv(text) {
    const rows = parseCsv(text);
    const { i, col } = headerIndex(rows, ['Transaction ID', 'Date', 'Amount']);
    const out = [];
    for (const r of rows.slice(i + 1)) {
      const id = cell(r, col, 'Transaction ID');
      const status = cell(r, col, 'Status');
      const type = cell(r, col, 'Transaction Type');
      if (!id || /^failed$/i.test(status) || /notification/i.test(type)) continue;
      const name = cell(r, col, 'Name of sender/receiver');
      const notes = cell(r, col, 'Notes');
      out.push({
        source: 'csv', source_id: 'cashapp:' + id,
        txn_date: cell(r, col, 'Date').slice(0, 10), posted_date: null,
        amount_minor: looseMinor(cell(r, col, 'Amount')), currency: cell(r, col, 'Currency') || 'USD',
        // On Cash Card purchases Notes holds the store, not a note.
        description: (name ? notes : '').slice(0, 500),
        merchant: (name || notes).slice(0, 200),
        category: '', txn_type: type.slice(0, 40),
        status: /refund|fail/i.test(status) ? 'pending' : 'booked',
      });
    }
    return out;
  }

  // Which export a file is, by its header: 'applecard', 'venmo', 'paypal', 'cashapp', or null.
  function detectExport(text) {
    const head = parseCsv(String(text).slice(0, 20000)).slice(0, 12).map((r) => r.map((c) => c.trim()));
    const has = (...names) => head.some((r) => names.every((n) => r.includes(n)));
    if (has('Transaction Date', 'Clearing Date', 'Amount (USD)')) return 'applecard';
    if (has('ID', 'Datetime', 'Amount (total)')) return 'venmo';
    if (has('Gross', 'Balance Impact')) return 'paypal';
    if (has('Transaction ID', 'Name of sender/receiver')) return 'cashapp';
    return null;
  }
  async function parseAnyExport(text) {
    const kind = detectExport(text);
    if (kind === 'applecard') return { kind, rows: await parseAppleCardCsv(text) };
    if (kind === 'venmo') return { kind, rows: parseVenmoCsv(text) };
    if (kind === 'paypal') return { kind, rows: parsePayPalCsv(text) };
    if (kind === 'cashapp') return { kind, rows: parseCashAppCsv(text) };
    throw new Error(NOT_A_FILE);
  }

  // Any bank's file (Decision 078). One algorithm with apple/Core/Money/BankFile.swift;
  // goldens: tests/fixtures/bank-files.json, read by both suites. What the file does not
  // settle (which number is the day, the currency, which sign is spending) is asked of the
  // person before anything is kept, never guessed in silence.
  const BANK = {
    date: ['transaction date', 'date', 'trans date', 'date of transaction', 'booking date', 'date completed', 'completed date', 'posting date', 'posted date', 'started date', 'value date',
      'buchungstag', 'buchungsdatum', 'buchung', 'datum', 'transaktionsdatum', 'transactiedatum', 'boekdatum', 'fecha', 'fecha operacion', 'fecha de operacion', 'fecha de la operacion', 'date operation', 'date de l operation', 'date de comptabilisation', 'date comptable',
      'data', 'data operazione', 'data contabile', 'data movimento', 'data mov', 'bokforingsdag', 'bokforingsdatum', 'bokforingsdato', 'dato'],
    amount: ['amount', 'transaction amount', 'value', 'gross', 'betrag', 'umsatz', 'brutto', 'montant', 'brut', 'importe', 'importo', 'valor', 'bedrag', 'belopp', 'belop', 'beloeb', 'cad', 'suma'],
    out: ['debit', 'debit amount', 'money out', 'paid out', 'withdrawal', 'withdrawals', 'withdrawal amount', 'withdrawal amt', 'soll', 'cargo', 'cargos', 'debito', 'addebiti', 'uscite', 'dare'],
    in: ['credit', 'credit amount', 'money in', 'paid in', 'deposit', 'deposits', 'deposit amount', 'deposit amt', 'haben', 'abono', 'abonos', 'credito', 'accrediti', 'entrate', 'avere'],
    side: ['af bij', 'debit credit', 'credit debit', 'dr cr', 'cr dr', 'direction'],
    name: ['merchant', 'merchant name', 'payee', 'counter party', 'counterparty', 'beguenstigter zahlungspflichtiger', 'begunstigter zahlungspflichtiger', 'auftraggeber empfanger', 'zahlungsempfanger', 'empfanger', 'naam omschrijving', 'name', 'description', 'transaction description', 'description 1', 'details', 'transaction details', 'narrative', 'narration', 'particulars', 'text', 'tekst',
      'libelle', 'libelle operation', 'concepto', 'descripcion', 'descrizione', 'causale', 'descricao', 'omschrijving', 'beskrivning', 'verwendungszweck', 'buchungstext', 'mededelingen', 'description 2', 'memo', 'reference', 'remarks', 'notes'],
    currency: ['currency', 'ccy', 'wahrung', 'waehrung', 'devise', 'divisa', 'moneda', 'valuta', 'munt', 'moeda'],
    category: ['category', 'kategorie', 'categorie', 'categoria'],
  };
  const SYMBOL = { '\u00A3': 'GBP', '\u20AC': 'EUR', '\u20B9': 'INR', '\u20A9': 'KRW', '\u20AA': 'ILS', '\u20BA': 'TRY', '\u20B1': 'PHP' };
  const THREE_DECIMALS = new Set(['BHD', 'IQD', 'JOD', 'KWD', 'LYD', 'OMR', 'TND']);
  const NOT_A_FILE = 'CentMemo couldn\u2019t find a date and an amount in this file. It reads CSV files from a bank, Apple Card, Venmo, PayPal, or Cash App.';
  const headerWords = (h) => String(h).normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\([^)]*\)/g, ' ').replace(/[^a-z0-9]+/g, ' ').trim();

  // "-1.234,56", "1,234.56-", "(12.00)", "\u00A35", "4 200 kr", "12.34 CR" -> hundredths. The last
  // separator is the decimal one when one or two digits follow it.
  function bankAmount(text) {
    let s = String(text).trim();
    const word = (/\b(cr|dr)\b\.?$/i.exec(s) || [])[1];
    s = s.replace(/\u2212/g, '-');
    const neg = /^\(.*\)$/.test(s) || /^[^\d]*-/.test(s) || /-$/.test(s) || /^dr$/i.test(word || '');
    const d = s.replace(/[^\d.,]/g, '').replace(/[.,]+$/, '');
    const m = /^(.*?)(?:([.,])(\d{1,2}))?$/.exec(d);
    const whole = m[1].replace(/[.,]/g, '');
    if (!/\d/.test(d) || (m[2] && m[1].includes(m[2])) || (m[1] && !/^\d{1,3}(?:([.,])\d{3})?(?:\1\d{3})*$|^\d+$|^\d{1,2}(?:,\d{2})*,\d{3}$/.test(m[1]))) throw new Error('Not an amount: ' + text);
    const minor = Number(whole || 0) * 100 + Number((m[3] || '').padEnd(2, '0'));
    if (!Number.isSafeInteger(minor)) throw new Error('Amount too large: ' + text);
    return neg ? -minor : minor;
  }

  const MONTHS = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
  // Parts of a date: { y, m, d } when the text settles it, { a, b, y } when only an order can.
  function dateParts(text) {
    const s = String(text).trim();
    const year = (y) => y.length === 2 ? 2000 + Number(y) : Number(y);
    let m;
    if ((m = /^(\d{4})[-\/.](\d{1,2})[-\/.](\d{1,2})(?!\d)/.exec(s)) || (m = /^(\d{4})(\d{2})(\d{2})$/.exec(s))) return { y: Number(m[1]), m: Number(m[2]), d: Number(m[3]) };
    if ((m = /^(\d{1,2})\.\s?(\d{1,2})\.\s?(\d{4}|\d{2})(?!\d)/.exec(s))) return { y: year(m[3]), m: Number(m[2]), d: Number(m[1]) };
    if ((m = /^(\d{1,2})[-\/ ](\d{1,2})[-\/ ](\d{4}|\d{2})(?!\d)/.exec(s))) return { a: Number(m[1]), b: Number(m[2]), y: year(m[3]) };
    if ((m = /^(\d{1,2})[- ]([a-z]{3})[a-z]*\.?,?[- ](\d{4}|\d{2})(?!\d)/i.exec(s)) && MONTHS.includes(m[2].toLowerCase())) return { y: year(m[3]), m: MONTHS.indexOf(m[2].toLowerCase()) + 1, d: Number(m[1]) };
    if ((m = /^([a-z]{3})[a-z]*\.? (\d{1,2}),? (\d{4})(?!\d)/i.exec(s)) && MONTHS.includes(m[1].toLowerCase())) return { y: Number(m[3]), m: MONTHS.indexOf(m[1].toLowerCase()) + 1, d: Number(m[2]) };
    return null;
  }
  // 'dmy', 'mdy', or null when every date could be read both ways ('dmy' too when none needs an order).
  function dateOrder(texts) {
    const p = texts.map(dateParts).filter((x) => x && x.a);
    if (!p.length || p.some((x) => x.a > 12)) return 'dmy';
    return p.some((x) => x.b > 12) ? 'mdy' : null;
  }
  function bankDate(text, order) {
    const p = dateParts(text);
    const y = p && p.y, m = p && (p.a ? (order === 'mdy' ? p.a : p.b) : p.m), d = p && (p.a ? (order === 'mdy' ? p.b : p.a) : p.d);
    const t = p && new Date(Date.UTC(y, m - 1, d));
    if (!p || t.getUTCMonth() !== m - 1 || t.getUTCDate() !== d) throw new Error('Not a date: ' + text);
    return y + '-' + String(m).padStart(2, '0') + '-' + String(d).padStart(2, '0');
  }

  // The file, read as far as the file settles it: { records, order, currency, spending }.
  // spending: -1 when a minus sign is money spent, 1 when a plain number is, null when it says so itself.
  function readBankFile(text) {
    const tries = [',', ';', '\t'].map((delimiter) => {
      const rows = parseCsv(text, delimiter);
      const at = rows.slice(0, 40).findIndex((r) => { const w = r.map(headerWords); return BANK.date.some((t) => w.includes(t)) && (BANK.amount.some((t) => w.includes(t)) || BANK.out.some((t) => w.includes(t))); });
      return { rows, at };
    });
    const { rows, at } = tries.find((t) => t.at >= 0) || {};
    if (!rows) throw new Error(NOT_A_FILE);
    const head = rows[at], words = head.map(headerWords);
    const col = (k) => { const t = BANK[k].find((x) => words.includes(x)); return t ? words.indexOf(t) : -1; };
    const c = { date: col('date'), amount: col('amount'), out: col('out'), in: col('in'), side: col('side'), currency: col('currency'), category: col('category') };
    const names = BANK.name.filter((t) => words.includes(t)).map((t) => words.indexOf(t));
    const split = c.out >= 0 && (c.in >= 0 || c.amount < 0);
    const cell = (r, i) => (i >= 0 ? String(r[i] || '').trim() : '');
    const codeIn = (t) => { const m = /\b([A-Z]{3})\b/.exec(t); return m && m[1] !== 'AMT' ? m[1] : (Object.entries(SYMBOL).find(([k]) => t.includes(k)) || [])[1] || null; };
    const records = [];
    let shown = null;
    for (const r of rows.slice(at + 1)) {
      const date = cell(r, c.date), raw = split ? [cell(r, c.out), cell(r, c.in)] : [cell(r, c.amount)];
      if (!/\d/.test(date) || !raw.some((x) => /\d/.test(x))) continue;
      let amount;
      if (split) amount = Math.abs(/\d/.test(raw[1]) ? bankAmount(raw[1]) : 0) - Math.abs(/\d/.test(raw[0]) ? bankAmount(raw[0]) : 0);
      else amount = bankAmount(raw[0]);
      if (!split && c.side >= 0) amount = Math.abs(amount) * (/^(debit|dr|d|af|out|soll|s)$/i.test(cell(r, c.side)) ? -1 : 1);
      if (!amount) continue;
      const code = cell(r, c.currency);
      shown = shown || codeIn(raw.join(' '));
      const words2 = names.map((i) => cell(r, i)).filter(Boolean);
      records.push({ date, amount, currency: /^[A-Z]{3}$/.test(code) ? code : null, name: words2[0] || '', note: [...new Set(words2)].join(' '), category: cell(r, c.category) });
    }
    const own = codeIn(cell(head, split ? c.out : c.amount)) || shown;
    const less = records.filter((r) => r.amount < 0).length;
    return { records, order: dateOrder(records.map((r) => r.date)), currency: records.length && records.every((r) => r.currency) ? 'each' : own,
      spending: split || c.side >= 0 ? null : (less * 2 >= records.length ? -1 : 1) };
  }

  // A bank file's rows once the person has answered: { account, order, currency, spending }.
  async function bankRows(file, answers) {
    const seen = new Map(), out = [], account = String(answers.account).trim();
    for (const r of file.records) {
      const currency = r.currency || answers.currency;
      if (THREE_DECIMALS.has(currency)) throw new Error('CentMemo can\u2019t keep ' + currency + ' amounts yet.');
      const row = { source: 'csv', source_id: '', txn_date: bankDate(r.date, answers.order), posted_date: null, amount_minor: answers.spending === 1 ? -r.amount : r.amount, currency,
        description: r.note.slice(0, 500), merchant: r.name.slice(0, 200), category: r.category.slice(0, 80), txn_type: '', status: 'booked' };
      const key = [account.toLowerCase(), row.txn_date, String(row.amount_minor), currency, r.note].join('|');
      const n = seen.get(key) || 0;
      seen.set(key, n + 1);
      row.source_id = 'bank:' + (await sha256Hex(key)).slice(0, 32) + ':' + n;
      out.push(row);
    }
    return out;
  }
  const bankAccountId = async (name) => 'bank:' + (await sha256Hex(String(name).trim().toLowerCase())).slice(0, 32);

  // Any file a person brings: { kind, ask, rows(answers) }. ask holds only what the file left
  // open: order (which number is the day), currency, and spending (which sign is money spent).
  async function openFile(text) {
    const kind = detectExport(text);
    if (kind === 'paypal' && !payPalOrder(text)) {
      const { i, col } = headerIndex(parseCsv(text), ['Date', 'Gross', 'Transaction ID']);
      return { kind, ask: { order: cell(parseCsv(text)[i + 1], col, 'Date') }, records: parseCsv(text).slice(i + 1).map((r) => ({ name: cell(r, col, 'Name'), date: cell(r, col, 'Date') })), rows: async (a) => parsePayPalCsv(text, a.order) };
    }
    if (kind) { const { rows } = await parseAnyExport(text); return { kind, ask: {}, rows: async () => rows }; }
    const file = readBankFile(text);
    const ask = { account: true };
    if (!file.order) ask.order = (file.records[0] || {}).date;
    if (!file.currency) ask.currency = true;
    if (file.spending != null) ask.spending = file.spending;
    return { kind: 'bank', ask, first: file.records[0], records: file.records, rows: async (a) => bankRows(file, { order: file.order, currency: file.currency, spending: file.spending, ...a }) };
  }

  // Text from a file's bytes: UTF-8, UTF-16 with its mark, or the older encoding many banks still use.
  function fileText(buffer) {
    const b = new Uint8Array(buffer);
    if (b[0] === 0xff && b[1] === 0xfe) return new TextDecoder('utf-16le').decode(b);
    if (b[0] === 0xfe && b[1] === 0xff) return new TextDecoder('utf-16be').decode(b);
    try { return new TextDecoder('utf-8', { fatal: true }).decode(b); } catch (_) { return new TextDecoder('windows-1252').decode(b); }
  }

  // Store names (D8): the bank's descriptor cleaned for people, conservatively.
  // The raw string is always kept beside it; a rename the person makes wins.
  const PROCESSOR = /^(?:SQ|TST|SP|PP|PAYPAL|DD|GOOGLE|IC|POS|PY|BT)\s*\*\s*/i;
  function cleanMerchant(raw) {
    let s = String(raw || '').replace(/\s+/g, ' ').trim().replace(PROCESSOR, '').replace(/\s*\*.*$/, '');
    s = s.replace(/\s+(?:#\s*)?\d{3,}$/, '').replace(/\s+#\d+$/, '').trim();
    if (s && !/[a-z]/.test(s)) {
      s = s.toLowerCase().replace(/(^|[\s\-\/&('])([a-z])/g, (m, p1, c) => p1 + c.toUpperCase())
        .replace(/'([A-Z])(?=\s|$)/g, (m, c) => "'" + c.toLowerCase());
    }
    return s;
  }
  // One or two letters for the tile: first letters of the first two words
  // ("King Soopers" -> "KS"), skipping a leading "The".
  function merchantInitials(name) {
    const words = String(name || '').replace(/\.(?:com|net|org)$/i, '').split(/[^A-Za-z0-9]+/).filter(Boolean);
    if (words.length > 1 && /^the$/i.test(words[0])) words.shift();
    return words.slice(0, 2).map((w) => w[0].toUpperCase()).join('') || '?';
  }
  // Which of the tile hues a store wears: FNV-1a (32-bit) of its lowercased
  // name, mod `count`. Same on every platform (golden: tests/fixtures/merchant-names.json).
  function merchantHue(name, count) {
    let h = 0x811c9dc5;
    for (const b of new TextEncoder().encode(String(name || '').toLowerCase())) {
      h ^= b; h = Math.imul(h, 0x01000193) >>> 0;
    }
    return h % (count || 6);
  }

  // D8: a PostgREST ilike pattern that finds every raw descriptor a Setting's
  // name came from ("Blue Bottle Coffee" -> "*Blue*Bottle*Coffee*"); callers keep
  // only the rows whose cleaned name is exactly the Setting.
  function settingPattern(name) {
    const words = String(name || '').split(/[^A-Za-z0-9]+/).filter(Boolean);
    return words.length ? '*' + words.join('*') + '*' : '';
  }

  // DESIGN K1: what a month's spending went to, by the bank's category. It adds up to
  // the month's Spent. Same rule as Swift's CategorySpending (shared fixture).
  const categoryName = (t) => t.plain_category || t.category || 'No category';
  const isSpending = (t) => t.amount_minor < 0 && t.status !== 'rejected';
  // Each currency has its own total: amounts in two currencies are never added.
  function byCurrency(rows) {
    const sums = new Map();
    for (const t of rows) sums.set(t.currency || 'USD', (sums.get(t.currency || 'USD') || 0) + t.amount_minor);
    return [...sums].map(([currency, minor]) => ({ currency, minor })).sort((a, b) => a.currency.localeCompare(b.currency));
  }
  function byCategory(rows) {
    const parts = new Map();
    for (const t of rows) if (isSpending(t)) {
      const category = categoryName(t), currency = t.currency || 'USD', key = currency + category;
      if (!parts.has(key)) parts.set(key, { category, currency, spent: 0 });
      parts.get(key).spent -= t.amount_minor;
    }
    return [...parts.values()].sort((a, b) => b.spent - a.spent || (a.category < b.category ? -1 : a.category > b.category ? 1 : a.currency < b.currency ? -1 : 1));
  }
  // How a month's spending divides among themes. A memo counts under its first theme only.
  // What has no theme yet is one more part, last, with an empty name, so the parts add up to
  // the month's Spent. One bar can't hold two currencies, so it is the one most of the themed
  // purchases were in; with no theme there is no bar. Same rule as Swift's ThemeStrip.
  function byTheme(rows, themesOf) {
    const themed = rows.filter((t) => !t.skipped_at && isSpending(t) && themesOf(t)[0]);
    const count = new Map();
    for (const t of themed) count.set(t.currency || 'USD', (count.get(t.currency || 'USD') || 0) + 1);
    const currency = ([...count].sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1))[0] || [])[0];
    const sums = new Map();
    for (const t of themed) if ((t.currency || 'USD') === currency) sums.set(themesOf(t)[0], (sums.get(themesOf(t)[0]) || 0) - t.amount_minor);
    const parts = [...sums].map(([theme, spent]) => ({ theme, spent, currency })).sort((a, b) => b.spent - a.spent || a.theme.localeCompare(b.theme));
    if (!parts.length) return parts;
    // By the same rule as Spent, skipped purchases included.
    let rest = 0;
    for (const t of rows) if (isSpending(t) && (t.currency || 'USD') === currency) rest -= t.amount_minor;
    for (const p of parts) rest -= p.spent;
    return rest > 0 ? parts.concat({ theme: '', spent: rest, currency }) : parts;
  }

  // Decision 080: which of six kinds a category is, for the store tile's mark. Only the
  // category's own words count; anything else is no kind (never read from the store's name).
  const FAMILIES = { food: ['restaurants', 'grocery', 'groceries', 'food & drink', 'alcohol'],
    travel: ['gas', 'transportation', 'airlines', 'hotels', 'travel', 'automotive'],
    home: ['utilities', 'insurance', 'services', 'home', 'bills & utilities'],
    health: ['medical', 'health', 'health & wellness'], fun: ['entertainment'], shopping: ['shopping'] };
  function categoryFamily(category) {
    const k = String(category || '').trim().toLowerCase();
    return Object.keys(FAMILIES).find((f) => FAMILIES[f].includes(k)) || null;
  }

  const api = { categoryFamily, categoryName, isSpending, byCategory, byTheme, byCurrency, toMinor, formatMinor, parseCsv, isoDate, parseAppleCardCsv, sha256Hex, cleanMerchant, merchantInitials, merchantHue, settingPattern,
    looseMinor, parseVenmoCsv, parsePayPalCsv, parseCashAppCsv, detectExport, parseAnyExport,
    bankAmount, dateOrder, bankDate, readBankFile, bankRows, bankAccountId, openFile, fileText };
  if (typeof module === 'object' && module.exports) module.exports = api;
  root.CentMoney = api;
})(typeof globalThis !== 'undefined' ? globalThis : this);
