package immich

values: {
	// Prefix prepended to every service and network name. Volumes keep
	// upstream's plain names (library, postgres, ...).
	prefix: *"immich_" | string @init(prompt)

	// Host port the web UI listens on.
	timezone: *"Etc/UTC" | string

	// https://docs.immich.app/install/environment-variables/ - IMMICH_LOG_LEVEL
	log_level: *"log" | string

	// Run a dedicated microservices worker container next to the API server.
	// Disable to run all workers in the server container, matching upstream's
	// single immich-server compose service.
	microservices: *true | bool

	// Hardware-accelerated video transcoding (docker/hwaccel.transcoding.yml).
	// Applies to the server and microservices containers.
	transcoding: *"cpu" | "cpu" | "nvenc" | "quicksync" | "rkmpp" | "vaapi" | "vaapi-wsl" @init(prompt)

	// Hardware-accelerated machine learning (docker/hwaccel.ml.yml).
	// Also selects the matching -<backend> image tag for the ML container.
	ml_acceleration: *"cpu" | "cpu" | "armnn" | "cuda" | "rocm" | "openvino" | "openvino-wsl" | "rknn" @init(prompt)

	// Rootless mode (docker/docker-compose.rootless.yml): run every container
	// as uid/gid 1000 with no-new-privileges and NET_RAW dropped.
	rootless: *false | bool @init(prompt)

	// Prometheus monitoring (docker/prometheus.yml): scrapes the API (8081)
	// and microservices (8082) metrics endpoints.
	monitoring: *false | bool @init(prompt)

	// Host paths for media library and database (UPLOAD_LOCATION /
	// DB_DATA_LOCATION in .env). Empty = managed named volume.
	storage: {
		library:  *"" | string
		postgres: *"" | string
	}

	db: {
		name: *"immich" | string
		user: *"postgres" | string
		// Set to "HDD" when the database is not stored on SSDs.
		storage_type: *"SSD" | "SSD" | "HDD"
	}

	network: {
		// Attach to an existing engine network by name
		// ("" = project-local default network, or a chart-managed one when the
		// lib/network CIDR pair is answered).
		external: *"" | string @init(prompt)
	}
}
