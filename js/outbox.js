/**
 * CentOutbox (W3, Decision 069): memos written and not yet confirmed by the server, kept in
 * this browser under the person's own id. The twin of apple/Core/Networking/MemoOutbox.swift.
 */
(function (root) {
  'use strict';

  const PREFIX = 'centmemo-unsent-';

  // The server refused this memo itself (bad data, a gone purchase or theme): trying again
  // won't help, and it must not hold back the others. No signal and sign-in trouble will pass.
  const refused = (err) => /^(22|23|42501)/.test((err && err.code) || '');

  // `store` is localStorage or anything with getItem, setItem, removeItem, key, and length.
  function create(store) {
    const name = (who, id) => PREFIX + who + ':' + id;
    const keys = () => {
      const out = [];
      try { for (let i = 0; i < store.length; i++) out.push(store.key(i)); } catch (_) {}
      return out.filter((k) => k && k.startsWith(PREFIX));
    };
    // Builds before the id was in the key wrote "centmemo-unsent-<purchase>".
    const legacy = (k) => !k.slice(PREFIX.length).includes(':');
    const get = (k) => { try { return JSON.parse(store.getItem(k)); } catch (_) { return null; } };
    const remove = (k) => { try { store.removeItem(k); } catch (_) {} };
    const mine = (who) => keys().filter((k) => legacy(k) || k.startsWith(PREFIX + who + ':'));
    const idOf = (who, k) => (legacy(k) ? k.slice(PREFIX.length) : k.slice((PREFIX + who + ':').length));

    return {
      keep(who, id, d) { try { store.setItem(name(who, id), JSON.stringify(d)); } catch (_) {} },
      read(who, id) { return get(name(who, id)) || get(PREFIX + id); },
      /** The server now has `d`; anything written since stays. */
      sent(who, id, d) {
        for (const k of [name(who, id), PREFIX + id]) if (store.getItem(k) === JSON.stringify(d)) remove(k);
      },
      /** What is written is what the server already has: nothing to send. */
      forget(who, id) { remove(name(who, id)); remove(PREFIX + id); },
      count(who) { return mine(who).length; },
      /** Sends what it can; `save(id, draft)` throws when it can't. */
      async sendAll(who, save) {
        for (const k of mine(who)) {
          const d = get(k);
          if (!d) continue;
          try { await save(idOf(who, k), d); } catch (err) { if (refused(err)) continue; return; }
          if (store.getItem(k) === JSON.stringify(d)) remove(k);
        }
      },
      /** Sign-out and account deletion: none of this person's words stay in the browser. */
      clear(who) { mine(who).forEach(remove); },
    };
  }

  const api = { create, refused };
  if (typeof module === 'object' && module.exports) module.exports = api;
  root.CentOutbox = api;
})(typeof globalThis !== 'undefined' ? globalThis : this);
