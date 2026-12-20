/* מדידה אנונימית לדף תקציב 2027 -> טבלת page_events ב-Supabase של ניהול הלידים.
   לא נאסף שום מידע אישי: רק סוג האירוע, מקור ההגעה (utm / referrer) וסוג מכשיר.
   כל עוד SUPABASE_ANON_KEY ריק, המדידה כבויה ולא נשלח כלום. */
(function () {
  var SUPABASE_URL = 'https://vplqocqmlquajwwnyeby.supabase.co';
  var SUPABASE_ANON_KEY = ''; // להדביק כאן את ה-anon public key (אותו מפתח שנמצא בדשבורד הלידים)
  var PAGE = 'budget-2027';

  function store(kind) { try { return window[kind]; } catch (e) { return null; } }
  var ss = store('sessionStorage'), ls = store('localStorage');
  function get(s, k) { try { return s ? s.getItem(k) : null; } catch (e) { return null; } }
  function set(s, k, v) { try { if (s) s.setItem(k, v); } catch (e) {} }

  var sid = get(ss, 'b27_sid');
  if (!sid) { sid = Math.random().toString(36).slice(2) + Date.now().toString(36); set(ss, 'b27_sid', sid); }

  // מקור ההגעה: נשמר מהכניסה הראשונה בסשן, כדי שגם לחיצה מאוחרת תשויך לקמפיין הנכון
  var qs = new URLSearchParams(location.search);
  ['utm_source', 'utm_medium', 'utm_campaign', 'utm_content'].forEach(function (k) {
    if (qs.get(k)) set(ss, 'b27_' + k, qs.get(k).slice(0, 80));
  });
  if (!get(ss, 'b27_ref')) {
    var ref = '';
    try { ref = document.referrer ? new URL(document.referrer).hostname : ''; } catch (e) {}
    if (ref === location.hostname) ref = '';
    set(ss, 'b27_ref', ref || 'direct');
  }
  var device = /Mobi|Android|iPhone/i.test(navigator.userAgent) ? 'mobile' : 'desktop';

  function track(event, detail) {
    if (!SUPABASE_ANON_KEY) return;
    var row = {
      page: PAGE, event: event, detail: detail ? String(detail).slice(0, 80) : null,
      session_id: sid, device: device,
      utm_source: get(ss, 'b27_utm_source'), utm_medium: get(ss, 'b27_utm_medium'),
      utm_campaign: get(ss, 'b27_utm_campaign'), utm_content: get(ss, 'b27_utm_content'),
      referrer: get(ss, 'b27_ref')
    };
    try {
      fetch(SUPABASE_URL + '/rest/v1/page_events', {
        method: 'POST', keepalive: true,
        headers: { 'Content-Type': 'application/json', apikey: SUPABASE_ANON_KEY,
          Authorization: 'Bearer ' + SUPABASE_ANON_KEY, Prefer: 'return=minimal' },
        body: JSON.stringify(row)
      }).catch(function () {});
    } catch (e) {}
  }
  window.b27track = track;

  var isThanks = !!(document.body && document.body.getAttribute('data-page') === 'thanks');
  if (isThanks) {
    // רכישה נספרת פעם אחת לכל דפדפן, גם אם הקונה חוזר לדף התודה
    if (!get(ls, 'b27_bought')) { set(ls, 'b27_bought', '1'); track('purchase'); }
    else track('thanks_revisit');
  } else {
    track('view');
    var sent50 = false;
    window.addEventListener('scroll', function () {
      if (sent50) return;
      var h = document.documentElement.scrollHeight - innerHeight;
      if (h > 0 && scrollY / h >= 0.5) { sent50 = true; track('scroll_50'); }
    }, { passive: true });
  }

  document.addEventListener('click', function (e) {
    var a = e.target.closest && e.target.closest('[data-track], .js-pay, details summary');
    if (!a) return;
    if (a.matches('.js-pay')) {
      var where = a.closest('header') ? 'header' : a.closest('.sticky') ? 'sticky' : a.closest('.hero') ? 'hero'
        : a.closest('#buy') ? 'price' : 'features';
      track('buy_click', where);
    } else if (a.matches('details summary')) {
      if (a.parentNode.open) return; // רק פתיחה נספרת
      if (a.hasAttribute('data-track')) track(a.getAttribute('data-track'));
      else track('faq_open', a.textContent.trim());
    } else {
      track(a.getAttribute('data-track'));
    }
  }, true);
})();
