// Bridge between the Dart app and posthog-js (stubbed by the snippet in
// index.html). Dart calls window.hmmAnalytics with plain strings, so the
// interop surface stays tiny and the PostHog config lives in one place.
//
// Nothing loads until Dart calls start(): the snippet's init() is what fetches
// posthog-js, so a visitor who has opted out (or a build with no project key)
// never contacts PostHog at all.
(function () {
  // posthog-js adds the page URL to every event ($current_url, $pathname,
  // $host, $referrer, $initial_*, $session_entry_url, ...). Our paths carry
  // BGG usernames and filters, so any property that looks like a URL is
  // dropped before send. Page identity comes from the route pattern Dart sends.
  var URL_PROPERTY = /url|href|pathname|host|referr/i;

  function scrub(properties) {
    if (!properties) return;
    Object.keys(properties).forEach(function (key) {
      if (URL_PROPERTY.test(key)) delete properties[key];
    });
  }

  function beforeSend(event) {
    if (!event) return null;
    scrub(event.properties);
    scrub(event.$set);
    scrub(event.$set_once);
    return event;
  }

  var started = false;

  window.hmmAnalytics = {
    start: function (projectKey) {
      if (started || !window.posthog) return;
      started = true;
      window.posthog.init(projectKey, {
        api_host: 'https://eu.i.posthog.com',
        defaults: '2026-08-30',
        // Cookieless: identity and flags live in page memory only, so each
        // visit is a fresh anonymous session and nothing needs consent.
        persistence: 'memory',
        // Flutter draws to a canvas, so DOM autocapture sees nothing useful.
        autocapture: false,
        // Dart reports screens itself with the route pattern, not the URL.
        capture_pageview: false,
        capture_pageleave: false,
        disable_session_recording: true,
        save_referrer: false,
        before_send: beforeSend,
      });
    },

    capture: function (event, propertiesJson) {
      if (!started) return;
      window.posthog.capture(
        event,
        propertiesJson ? JSON.parse(propertiesJson) : {}
      );
    },

    // Resolves to the visitor's variant of `flag` (a string), or null if
    // PostHog isn't running, the flag is off, or flags take longer than
    // `timeoutMs` to load. Reading a flag records an exposure, so after a
    // timeout the flag is deliberately never read: the app has already gone
    // with the default and the visitor must not be counted in a variant.
    variant: function (flag, timeoutMs) {
      if (!started) return Promise.resolve(null);
      return new Promise(function (resolve) {
        var settled = false;
        var timer = setTimeout(function () {
          settled = true;
          resolve(null);
        }, timeoutMs);
        window.posthog.onFeatureFlags(function () {
          if (settled) return;
          settled = true;
          clearTimeout(timer);
          var value = window.posthog.getFeatureFlag(flag);
          resolve(typeof value === 'string' ? value : null);
        });
      });
    },
  };
})();
