{
  self,
  flake,
  ...
}: {
  flake.nixosModules.searxng = {...}: {
    services.searx = {
      enable = true;
      redisCreateLocally = true;
      settings = {
        search.formats = [
          "html"
          "json"
        ];

        # With default_lang = "auto" and no Accept-Language header (the DSH
        # web-search client sends none), SearXNG resolves the language to
        # "all", and DuckDuckGo then answers with a CAPTCHA:
        # https://github.com/searxng/searxng/issues/6779
        search.default_lang = "en-US";

        # Engine list re-probed live on 2026-12-13 through
        # /search?format=json&engines=<name> (the 2026-10-13 probe that
        # originally picked these is in git history). Results: yandex and
        # duckduckgo web still serve (10 each); bing, yahoo, gmx and yep
        # answer 0 results from this host now, so they are disabled instead
        # of being queried for nothing on every search. yandex is the most
        # reliable survivor but logs aggressively -- candidate to drop once
        # the new engines prove out. startpage (Google proxy, no query
        # logging), brave and mojeek (independent indexes) were added the
        # same day for privacy; all answered 200 from this host. Brave 429'd
        # through searxng back in October -- if it does again, drop that one.
        engines = [
          {
            name = "startpage";
            disabled = false;
          }
          {
            name = "brave";
            disabled = false;
          }
          {
            name = "mojeek";
            disabled = false;
          }
          {
            name = "duckduckgo web";
            disabled = false;
          }
          {
            name = "yandex";
            disabled = false;
          }
          # 0 results from this host as of 2026-12-13 (were 10/7/10/20 on
          # 2026-10-13):
          {
            name = "bing";
            disabled = true;
          }
          {
            name = "yahoo";
            disabled = true;
          }
          {
            name = "gmx";
            disabled = true;
          }
          {
            name = "yep";
            disabled = true;
          }
          # Shared-key CSE only ever answers "unusual traffic" here.
          {
            name = "google cse";
            disabled = true;
          }
        ];
      };
      settings.server = {
        bind_address = "0.0.0.0";
        port = 8900;
        # Random 256-bit key (was the hostname: a guessable session/CSRF
        # signing key). Rotating it only invalidates existing web sessions.
        secret_key = "91f535cce80894b770b9da7fdfe8b0e193b4b7c1c3d0bd78232de258068e4dfc";
        # Fetch result thumbnails server-side so browsers never hit engine
        # CDNs directly.
        image_proxy = true;
      };
    };
  };
}
