package immich

// One-time PostgreSQL major upgrade (14 -> 19). Runs as a pre-upgrade phase
// step gated on major-upgrade (v3 -> v4) or manual (octo upgrade --force).
// major-upgrade.sh is convergent - re-runs no-op once the new cluster exists.
// The image entrypoint is bypassed (with command "postgres" it would migrate
// and then serve forever), so PGDATA/PGDATAOLD mirror its re-pointing for a
// volume mounted at /var/lib/postgresql/data, and the password is read from
// the secret file the entrypoint would have resolved.
//
// #Step has no service inheritance: the old pre_start hook inherited image,
// volumes, and secrets from the db service; the step declares them explicitly.
lifecycle: {
	steps: "db-migrate": {
		image:      "ghcr.io/immich-app/postgres:19-vectorchord1.5.0-upgrade"
		entrypoint: ["/bin/sh", "-c"]
		command: ["export POSTGRES_PASSWORD=\"$(cat /run/secrets/db_password 2>/dev/null || true)\"; exec /usr/local/bin/major-upgrade.sh"]
		environment: {
			PGDATA:        "/var/lib/postgresql/data/19"
			PGDATAOLD:     "/var/lib/postgresql/data"
			POSTGRES_USER: values.db.user
			POSTGRES_DB:   values.db.name
		}
		volumes: [_postgresMount]
		secrets: ["db_password"]
		when: ["major-upgrade", "manual"]
	}
	run: "pre-upgrade": ["db-migrate"]
}
