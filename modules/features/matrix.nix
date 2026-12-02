{self, ...}: {
  flake.nixosModules.matrix = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.matrix;
    # Everything a client touches goes through nginx: synapse itself only
    # listens on localhost. 8080 is the public (tailnet) entry point.
    # HTTPS is NOT cosmetic: Element refuses to start at all outside a secure
    # context ("Browser missing feature: crypto/securecontext" -> the
    # unsupported-browser page, blank after continue; verified with headless
    # chromium against the http vhost). Browsers only expose WebCrypto over
    # https or localhost, so a self-signed cert (below) is the tailnet answer.
    baseUrl = "https://${cfg.serverName}:8080";
  in {
    options.matrix.serverName = lib.mkOption {
      type = lib.types.str;
      description = ''
        Matrix server_name for this homeserver. It is baked into every
        user ID (@user:<serverName>) and can never be changed afterwards
        -- if the server might ever go public, put the future domain here
        from day one.
      '';
    };

    config = {
      # The module defaults to the psycopg2 backend (stateVersion >= 18.03);
      # these two lines are the declarative form of the manual
      # CREATE ROLE/CREATE DATABASE step in the nixpkgs matrix docs.
      # Synapse connects over the unix socket, so peer auth needs no password.
      # TRAP: ensureDatabases copies the CLUSTER's locale. On a cluster
      # initdb'd under i18n.defaultLocale = en_US.UTF-8 (lingangu) the DB
      # gets en_US.UTF-8 collation, and synapse refuses to start
      # ("incorrect collation of 'en_US.UTF-8'. Should be 'C'" -- postgres.py
      # compares exactly, C.UTF-8 rejected too). One-time fix while the DB
      # is still empty:
      #   sudo -u postgres psql -d postgres -c 'DROP DATABASE "matrix-synapse";' \
      #   && sudo -u postgres psql -d postgres -c "CREATE DATABASE \"matrix-synapse\" OWNER \"matrix-synapse\" TEMPLATE template0 ENCODING 'UTF8' LC_COLLATE 'C' LC_CTYPE 'C';"
      services.postgresql = {
        enable = true;
        ensureUsers = [
          {name = "matrix-synapse";}
        ];
        ensureDatabases = ["matrix-synapse"];
      };

      services.matrix-synapse = {
        enable = true;

        # register_new_matrix_user on PATH -- the closed-registration story:
        # nobody can self-register, accounts are made on the host with the
        # shared secret. See the preStart block below for the secret file.
        # The nixpkgs module's wrapper (installed as
        # matrix-synapse-register_new_matrix_user, synapse.nix:65) auto-appends
        # ALL config files (homeserver.yaml + extraConfigFiles) and the
        # listener URL -- pass the user flags ONLY; repeating -c/URL double-fills
        # the positional and argparse dies with "unrecognized arguments":
        #   sudo matrix-synapse-register_new_matrix_user -a
        enableRegistrationScript = true;

        settings = {
          server_name = cfg.serverName;
          public_baseurl = baseUrl;

          enable_registration = false;

          listeners = [
            {
              port = 8008;
              # localhost only -- the nginx vhost below is the only front door.
              bind_addresses = [
                "127.0.0.1"
                "::1"
              ];
              type = "http";
              tls = false;
              x_forwarded = true;
              resources = [
                {
                  names = [
                    "client"
                    "federation"
                  ];
                  compress = true;
                }
              ];
            }
          ];

          # Outbound federation works (synapse dials out); inbound cannot,
          # since nothing public can reach this box. Chatting with users on
          # other homeservers through shared rooms still works best-effort.
          allow_federation = true;
        };

        # The registration secret must NOT go through the nix store
        # (AGENTS.md hard rule), so it is generated once into the service
        # state dir at first start and included via --config-path.
        extraConfigFiles = ["/var/lib/matrix-synapse/registration-secret.yaml"];
      };

      # Create the secret on first activation, as the service user, 0600.
      systemd.services.matrix-synapse.preStart = lib.mkAfter ''
        if [ ! -e /var/lib/matrix-synapse/registration-secret.yaml ]; then
          (umask 077; printf 'registration_shared_secret: %s\n' "$(${pkgs.openssl}/bin/openssl rand -hex 32)" > /var/lib/matrix-synapse/registration-secret.yaml)
        fi
      '';

      # Self-signed cert for the nginx vhost, generated once on first
      # activation and kept in state (never the nix store -- key material,
      # same rule as the registration secret). Clicking through the browser
      # warning is enough for Element's secure-context gate; or import the
      # .crt into a device's trust store once to silence it. Regenerate by
      # deleting both files + restarting nginx (10-year validity).
      # nginx.service runs as User=nginx (module default), ExecStartPre's
      # `nginx -t` included -- root-owned 0600 files make that test die with
      # 'cannot load certificate ... Permission denied' and the whole
      # activation with it. Hence the ownership lines, re-applied on every
      # start so existing files self-heal.
      systemd.services.matrix-tls-cert = {
        description = "Generate the self-signed Matrix TLS cert (first time only)";
        serviceConfig.Type = "oneshot";
        script = let
          tlsDir = "/var/lib/matrix-tls";
          crt = "${tlsDir}/${cfg.serverName}.crt";
          key = "${tlsDir}/${cfg.serverName}.key";
        in ''
          install -d -m 0755 ${tlsDir}
          if [ ! -e ${crt} ]; then
            (umask 077; ${pkgs.openssl}/bin/openssl req -x509 -newkey rsa:2048 -nodes \
              -keyout ${key} -out ${crt} -days 3650 \
              -subj "/CN=${cfg.serverName}" \
              -addext "subjectAltName=DNS:${cfg.serverName}")
          fi
          chown root:nginx ${crt} ${key}
          chmod 0644 ${crt}
          chmod 0640 ${key}
        '';
      };

      # nginx -t in nginx's pre-start reads the cert files, so the generator
      # must run first (these two render as Requires=/After= in [Unit]).
      systemd.services.nginx = {
        requires = ["matrix-tls-cert.service"];
        after = ["matrix-tls-cert.service"];
      };

      services.nginx = {
        enable = true;
        recommendedGzipSettings = true;
        recommendedProxySettings = true;
        virtualHosts = {
          # Tailnet-only by construction: no firewall port is opened, so
          # this is reachable only via the trusted tailscale0 interface
          # (same posture as searxng). Element devs advise against serving
          # the client on the same origin as the homeserver; on a
          # tailnet-only box that trade is acceptable -- revisit if this
          # ever gets a public domain.
          "${cfg.serverName}" = {
            # onlySSL + ssl=true on the listen lines: the module renders
            # "listen ... ssl" and emits ssl_certificate/key; plain http on
            # 8080 then just gets nginx's 400, which is what we want -- no
            # redirect block (forceSSL's 301 would drop the :8080 port).
            onlySSL = true;
            sslCertificate = "/var/lib/matrix-tls/${cfg.serverName}.crt";
            sslCertificateKey = "/var/lib/matrix-tls/${cfg.serverName}.key";
            listen = [
              {
                addr = "0.0.0.0";
                port = 8080;
                ssl = true;
              }
              {
                # Bracketed: the nginx module renders "listen <addr>:<port>",
                # so bare "::" emits "listen :::8080" and nginx -t dies with
                # 'invalid port in ":::8080"' (a failed pre-start; eval never
                # catches this). nginx wants IPv6 literals as [::]:port.
                addr = "[::]";
                port = 8080;
                ssl = true;
              }
            ];
            root = pkgs.element-web.override {
              conf = {
                default_server_config."m.homeserver" = {
                  base_url = baseUrl;
                  # wrapper default carries server_name "matrix.org" under
                  # the base_url -- Element matches it against the connecting
                  # homeserver, so it must be ours.
                  server_name = cfg.serverName;
                };
              };
            };
            locations."= /.well-known/matrix/client".extraConfig = ''
              default_type application/json;
              add_header Access-Control-Allow-Origin *;
              return 200 '${builtins.toJSON {"m.homeserver".base_url = baseUrl;}}';
            '';
            # A trailing slash must NOT be used for the /_matrix proxy.
            locations."/_matrix".proxyPass = "http://[::1]:8008";
            locations."/_synapse/client".proxyPass = "http://[::1]:8008";
          };
        };
      };
    };
  };
}
