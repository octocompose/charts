package ncps

// The main service keeps the prefix without its trailing "-".
services: "\(_app)": {
	image:   "ghcr.io/kalbasit/ncps:v0.10.1"
	restart: "unless-stopped"
	ports: ["\(values.port):8501"]
	volumes: ["\(values.prefix)storage:/storage"]
	pre_start: [
		{
			image: "docker.io/library/busybox:glibc"
			command: ["/bin/sh", "-c", "mkdir -m 0755 -p /storage/var && mkdir -m 0700 -p /storage/var/ncps && mkdir -m 0700 -p /storage/var/ncps/db"]
		},
		{
			command: ["/bin/ncps", "migrate", "up", "--cache-database-url=sqlite:/storage/var/ncps/db/db.sqlite", "--analytics-reporting-enabled=false"]
		},
	]
	command: [
		"/bin/ncps",
		"serve",
		"--analytics-reporting-enabled=false",
		"--cache-hostname=\(values.hostname)",
		"--cache-storage-local=/storage",
		"--cache-database-url=sqlite:/storage/var/ncps/db/db.sqlite",
		for u in values.upstreams {
			"--cache-upstream-url=\(u.url)"
		},
		for u in values.upstreams {
			"--cache-upstream-public-key=\(u.public_key)"
		},
		"--cache-upstream-dialer-timeout=15s",
		"--cache-upstream-response-header-timeout=30s",
	]
}

volumes: "\(values.prefix)storage": {}
