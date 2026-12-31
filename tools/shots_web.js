// The stand-in server for CentMemo's web pictures (tools/shots.json). Invented purchases and memos, the people and places of
// tests/fixtures/applecard-demo.csv: nothing here is anyone's money. Every request to the real server is answered from here.
(() => {
  const HOST = 'qucsmmazfalbyduxlavl.supabase.co';
  const user = { id: '00000000-0000-4000-8000-000000000001', email: 'sam.rivera@example.com', aud: 'authenticated', role: 'authenticated',
    app_metadata: { provider: 'apple' }, user_metadata: {}, created_at: '2026-01-05T17:00:00Z' };
  const b64 = (o) => btoa(JSON.stringify(o)).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');
  const token = [b64({ alg: 'HS256', typ: 'JWT' }), b64({ sub: user.id, exp: 2000000000, role: 'authenticated' }), 'shots'].join('.');
  localStorage.setItem('sb-qucsmmazfalbyduxlavl-auth-token', JSON.stringify({ access_token: token, refresh_token: 'shots', token_type: 'bearer',
    expires_in: 3600, expires_at: 2000000000, user }));

  const id = (n) => `a0000000-0000-4000-8000-0000000000${String(n).padStart(2, '0')}`;
  const themes = [
    { id: id(91), name: 'Time with my kids', color: 'sky', created_at: '2026-02-01T00:00:00Z' },
    { id: id(92), name: 'Great meals', color: 'apricot', created_at: '2026-02-01T00:00:01Z' },
    { id: id(93), name: 'Being outside', color: 'pistachio', created_at: '2026-02-01T00:00:02Z' },
  ];
  const rows = [
    ['2026-06-13', 'Tattered Cover', 3812, 'Shopping'], ['2026-06-12', 'Blue Pan Pizza', 6437, 'Restaurants'],
    ['2026-06-11', 'King Soopers', 14286, 'Grocery'], ['2026-06-10', 'Denver Zoo', 8200, 'Entertainment'],
    ['2026-06-08', 'Shell', 5120, 'Gas'], ['2026-06-07', 'Water Grill', 18640, 'Restaurants'],
    ['2026-06-06', 'Snowbird', 31200, 'Entertainment'], ['2026-06-05', 'Patagonia', 12900, 'Shopping'],
    ['2026-05-28', 'City Park Boathouse', 2400, 'Entertainment'], ['2026-05-19', 'Sweet Cow', 1875, 'Restaurants'],
    ['2026-05-09', 'Denver Botanic Gardens', 4600, 'Entertainment'], ['2026-04-18', 'Mount Falcon Trail Shop', 3250, 'Shopping'],
  ];
  const memos = {
    'Denver Zoo': ['First cold day of the year. The kids raced to the penguins and we stayed until closing.', [0, 2]],
    'Blue Pan Pizza': ['Birthday dinner. Ordered two pies because nobody could agree.', [1, 0]],
    'Water Grill': ['Anniversary. Worth every cent; we should do this more than once a year.', [1]],
    'Snowbird': ['Opening weekend lift ticket. Three runs before the wind closed the top.', [2]],
    'City Park Boathouse': ['Paddle boats. Ana steered us into the fountain twice and could not stop laughing.', [0, 2]],
    'Sweet Cow': ['Cones after the recital.', [0]],
    'Denver Botanic Gardens': ['The corpse flower had not opened yet. We are going back.', [2]],
  };
  const txns = rows.map(([date, merchant, amount, category], i) => {
    const memo = memos[merchant];
    return { id: id(i + 1), account_id: id(80), txn_date: date, posted_date: date, amount_minor: -amount, currency: 'USD',
      description: `${merchant.toUpperCase()} DENVER CO USA`, merchant, category, plain_category: category, txn_type: 'purchase', status: 'booked',
      skipped_at: null, source: 'csv', accounts: { display_name: 'Apple Card' }, attachments: [],
      memos: memo ? { body: memo[0], updated_at: `${date}T20:00:00Z`, transaction_id: id(i + 1),
        memo_values: memo[1].map((t) => ({ value_id: themes[t].id, life_values: { name: themes[t].name } })) } : null };
  });
  const tables = {
    transactions: txns, unexamined_transactions: txns.filter((t) => !t.memos), life_values: themes,
    memo_values: txns.flatMap((t) => (t.memos ? t.memos.memo_values.map((v) => ({ transaction_id: t.id, value_id: v.value_id })) : [])),
    memos: txns.filter((t) => t.memos).map((t) => ({ ...t.memos })), setting_places: [], setting_names: [], profiles: [{ ground: 'aqua' }],
    shares: [], accounts: [{ id: id(80), display_name: 'Apple Card', source: 'csv' }], attachments: [],
  };

  const json = (body, status = 200, headers = {}) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json', ...headers } });
  const like = (p) => new RegExp('^' + p.replace(/[.+?^${}()|[\]\\]/g, '\\$&').replace(/[*%]/g, '.*') + '$', 'i');
  const test = (row, column, rule) => {
    const [op, ...rest] = rule.split('.');
    const value = rest.join('.');
    const have = row[column];
    if (op === 'eq') return String(have) === value;
    if (op === 'gte') return have >= value;
    if (op === 'lte') return have <= value;
    if (op === 'in') return value.replace(/^\(|\)$/g, '').split(',').map((x) => x.replace(/"/g, '')).includes(String(have));
    if (op === 'ilike') return like(value).test(have || '');
    return true;
  };
  function table(name, url, method, prefer) {
    if (method !== 'GET' && method !== 'HEAD') return json([]);
    let out = [...(tables[name] || [])];
    const select = url.searchParams.get('select') || '';
    if (select.includes('memos!inner')) out = out.filter((r) => r.memos);
    for (const [key, rule] of url.searchParams) {
      if (['select', 'order', 'limit', 'offset', 'or', 'on_conflict'].includes(key)) continue;
      out = out.filter((r) => test(r, key, rule));
    }
    const either = url.searchParams.get('or');
    if (either) {
      const parts = either.replace(/^\(|\)$/g, '').split(',').map((p) => p.split('.'));
      out = out.filter((r) => parts.some(([column, ...rule]) => test(r, column, rule.join('.').replace(/"/g, ''))));
    }
    const order = url.searchParams.get('order');
    if (order) {
      const [column, way] = order.split(',')[0].split('.');
      out.sort((a, b) => String(a[column]).localeCompare(String(b[column])) * (way === 'desc' ? -1 : 1));
    }
    const all = out.length;
    const from = Number(url.searchParams.get('offset') || 0);
    out = out.slice(from, url.searchParams.has('limit') ? from + Number(url.searchParams.get('limit')) : undefined);
    const headers = /count=/.test(prefer) ? { 'content-range': `${from}-${from + Math.max(0, out.length - 1)}/${all}` } : {};
    return method === 'HEAD' ? new Response(null, { status: 200, headers }) : json(out, 200, headers);
  }
  function rpc(name) {
    if (name === 'memo_suggestions') {
      // The same three as the iPhone's (apple/Core/Shots/ShotsServer.swift): without a kind the card has no question.
      const why = [['first_visit', 'find'], ['biggest_month', 'groceries'], ['busy_day', 'shop']];
      return json(tables.unexamined_transactions.slice(0, 3).map((t, i) => ({ ...t, transaction_id: t.id, kind: why[i][0], moment: why[i][1] })));
    }
    if (name === 'claude_wallet') return json([{ offered: false, allowed: false }]);
    return json([]);
  }

  const real = window.fetch.bind(window);
  window.fetch = async (input, init = {}) => {
    const request = input instanceof Request ? input : null;
    const url = new URL(request ? request.url : input, location.href);
    if (url.hostname !== HOST) return real(input, init);
    const method = (init.method || (request && request.method) || 'GET').toUpperCase();
    const headers = new Headers(init.headers || (request && request.headers) || {});
    const rest = url.pathname.match(/^\/rest\/v1\/(rpc\/)?([\w]+)/);
    if (rest) return rest[1] ? rpc(rest[2]) : table(rest[2], url, method, headers.get('prefer') || '');
    if (url.pathname.startsWith('/auth/v1/user')) return json(user);
    return json({}, url.pathname.startsWith('/auth/') ? 200 : 404);
  };
  window.WebSocket = class { constructor() { this.readyState = 3; } send() {} close() {} addEventListener() {} removeEventListener() {} };
})();
