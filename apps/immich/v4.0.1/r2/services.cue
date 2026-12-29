package immich

import (
	net "github.com/octocompose/charts/lib/network/r1:network"
	pt "github.com/octocompose/charts/lib/ports/r1:ports"
	vk "github.com/octocompose/charts/packages/library/valkey:pkg"
)

// The postgres password is generated at deploy time, never stored here.
// Mounted as a compose secret file; the services read it via *_FILE variables
// (octoctl does not inject secrets as environment variables).
secrets: db_password: {
	"x-octocompose": generate: "urlsafe:32"
}

// Volume source for the media library: named volume by default, host path
// when values.storage.library is set (UPLOAD_LOCATION in .env).
_libraryMount: string
if values.storage.library == "" {
	_libraryMount: "library:/data"
}
if values.storage.library != "" {
	_libraryMount: "\(values.storage.library):/data"
}

// Same for the database (DB_DATA_LOCATION in .env).
_postgresMount: string
if values.storage.postgres == "" {
	_postgresMount: "postgres:/var/lib/postgresql/data"
}
if values.storage.postgres != "" {
	_postgresMount: "\(values.storage.postgres):/var/lib/postgresql/data"
}

// ML image tag gets a -<backend> suffix for accelerated inference
// (docker/hwaccel.ml.yml), e.g. immich-machine-learning:v4.0.1-cuda.
_mlImage: string
if values.ml_acceleration == "cpu" {
	_mlImage: "ghcr.io/immich-app/immich-machine-learning:v4.0.1"
}
if values.ml_acceleration != "cpu" {
	_mlImage: "ghcr.io/immich-app/immich-machine-learning:v4.0.1-\(values.ml_acceleration)"
}

// Security opts contributed by rootless mode, reused where a hwaccel backend
// adds its own (rkmpp/rknn), so the lists merge instead of conflicting.
_rootlessSecurityOpts: [...string]
if values.rootless {
	_rootlessSecurityOpts: ["no-new-privileges:true"]
}

// Hardening applied to every container in rootless mode
// (docker/docker-compose.rootless.yml).
_rootless: {
	if values.rootless {
		user:         "1000:1000"
		security_opt: _rootlessSecurityOpts
		cap_drop:     ["NET_RAW"]
	}
}

// Hardware transcoding backend (docker/hwaccel.transcoding.yml), applied to
// the server and microservices containers.
_transcoding: {
	if values.transcoding == "nvenc" {
		deploy: resources: reservations: devices: [{
			driver:       "nvidia"
			count:        1
			capabilities: ["gpu", "compute", "video"]
		}]
	}
	if values.transcoding == "quicksync" || values.transcoding == "vaapi" {
		devices: ["/dev/dri:/dev/dri"]
	}
	if values.transcoding == "vaapi-wsl" {
		devices: ["/dev/dri:/dev/dri", "/dev/dxg:/dev/dxg"]
		environment: LIBVA_DRIVER_NAME: "d3d12"
	}
	if values.transcoding == "rkmpp" {
		security_opt: ["systempaths=unconfined", "apparmor=unconfined", ..._rootlessSecurityOpts]
		group_add:    ["video"]
		devices: [
			"/dev/rga:/dev/rga",
			"/dev/dri:/dev/dri",
			"/dev/dma_heap:/dev/dma_heap",
			"/dev/mpp_service:/dev/mpp_service",
		]
	}
}

// Extra volume mounts required by the selected transcoding backend.
_transcodingVolumes: [for _, v in _transcodingVolumeMap {v}]
_transcodingVolumeMap: {
	if values.transcoding == "vaapi-wsl" {
		wsl: "/usr/lib/wsl:/usr/lib/wsl"
	}
}

// Hardware ML backend (docker/hwaccel.ml.yml), applied to the
// machine-learning container.
_mlAccel: {
	if values.ml_acceleration == "cuda" {
		deploy: resources: reservations: devices: [{
			driver:       "nvidia"
			count:        1
			capabilities: ["gpu"]
		}]
	}
	if values.ml_acceleration == "rocm" {
		group_add: ["video"]
		devices:   ["/dev/dri:/dev/dri", "/dev/kfd:/dev/kfd"]
	}
	if values.ml_acceleration == "openvino" {
		devices: ["/dev/dri:/dev/dri"]
	}
	if values.ml_acceleration == "openvino-wsl" {
		devices: ["/dev/dxg:/dev/dxg"]
	}
	if values.ml_acceleration == "armnn" {
		devices: ["/dev/mali0:/dev/mali0"]
	}
	if values.ml_acceleration == "rknn" {
		security_opt: ["systempaths=unconfined", "apparmor=unconfined", ..._rootlessSecurityOpts]
		devices:      ["/dev/dri:/dev/dri"]
	}
}

// Extra volume mounts required by the selected ML backend.
_mlVolumes: [for _, v in _mlVolumeMap {v}]
_mlVolumeMap: {
	if values.ml_acceleration == "openvino-wsl" {
		wsl: "/usr/lib/wsl:/usr/lib/wsl"
	}
	if values.ml_acceleration == "armnn" {
		mali_fw: "/lib/firmware/mali_csffw.bin:/lib/firmware/mali_csffw.bin:ro"
		mali_so: "/usr/lib/libmali.so:/usr/lib/libmali.so:ro"
	}
}

// The network (lib/network): values.network holds the CIDR pair and any
// static addresses, prompted at init; the ipam block renders once the pair
// is answered and every answered static becomes an attachment. Services
// attach to the implicit default network otherwise.
values: network: net.#Values

(net.#Static & {s: values.network}).out

// The published ports (lib/ports): values.ports holds each publishing
// service's bindings, keyed by the service's unprefixed name and filled
// from pt.#Host with the chart's default host side, prompted at init;
// pt.#Publish renders them into compose-spec ports, leaving an empty host
// side unpublished - which is how a reverse-proxied deployment clears the
// server's port.
values: ports: {
	"server": {
		"2283": pt.#Host & {host: *"2283" | string}
	}
	"prometheus": {
		"9090": pt.#Host & {host: *"9090" | string}
	} @init(on="values.monitoring")
}

// The valkey package's publishable ports (lib/ports via
// packages/library/valkey): bound the same way, under the service's
// unprefixed name.
values: ports: "redis": (vk.tags."v9" & {}).#Ports

services: {
	"\(values.prefix)server": {
		container_name: "\(values.prefix)server"
		image:          "ghcr.io/immich-app/immich-server:v4.0.1"
		restart:        "unless-stopped"
		(pt.#Publish & {s: values.ports.server}).out
		volumes: [_libraryMount, ..._transcodingVolumes]
		environment: {
			if values.microservices {
				IMMICH_WORKERS_INCLUDE: "api"
			}
			IMMICH_LOG_LEVEL: values.log_level
			TZ:               values.timezone
			DB_HOSTNAME:      "\(values.prefix)database"
			REDIS_HOSTNAME:   "\(values.prefix)redis"
			DB_DATABASE_NAME: values.db.name
			DB_USERNAME:      values.db.user
			DB_PASSWORD_FILE: "/run/secrets/db_password"
			// Default ML URL hardcodes immich-machine-learning, not the prefixed name.
			IMMICH_CONFIG_MACHINE_LEARNING_URLS: "http://\(values.prefix)machine-learning:3003"
		}
		secrets: ["db_password"]
		depends_on: {
			"\(values.prefix)redis": condition: "service_healthy"
			"\(values.prefix)database": {
				condition: "service_healthy"
				restart:   true
			}
			"\(values.prefix)machine-learning": condition: "service_healthy"
			if values.microservices {
				"\(values.prefix)microservices": condition: "service_healthy"
			}
		}
		// Explicit test: podman-compose does not inherit image HEALTHCHECKs, so
		// depends_on service_healthy needs one (upstream's disable: false only
		// works with docker). Uses the image's own healthcheck binary, in
		// CMD-SHELL form because nerdctl does not support CMD exec form.
		healthcheck: {
			test:         "immich-healthcheck"
			interval:     "10s"
			timeout:      "5s"
			retries:      3
			start_period: "5m"
		}
	} & _transcoding & _rootless

	if values.microservices {
		"\(values.prefix)microservices": {
			container_name: "\(values.prefix)microservices"
			image:          "ghcr.io/immich-app/immich-server:v4.0.1"
			restart:        "unless-stopped"
			volumes:        [_libraryMount, ..._transcodingVolumes]
			environment: {
				IMMICH_WORKERS_EXCLUDE: "api"
				IMMICH_LOG_LEVEL:       values.log_level
				TZ:                     values.timezone
				DB_HOSTNAME:            "\(values.prefix)database"
				REDIS_HOSTNAME:         "\(values.prefix)redis"
				DB_DATABASE_NAME:       values.db.name
				DB_USERNAME:            values.db.user
				DB_PASSWORD_FILE:       "/run/secrets/db_password"
				// Default ML URL hardcodes immich-machine-learning, not the prefixed name.
				IMMICH_CONFIG_MACHINE_LEARNING_URLS: "http://\(values.prefix)machine-learning:3003"
			}
			secrets: ["db_password"]
			depends_on: {
				"\(values.prefix)redis": condition: "service_healthy"
				"\(values.prefix)database": {
					condition: "service_healthy"
					restart:   true
				}
			}
			// Explicit test: podman-compose does not inherit image HEALTHCHECKs.
			// immich-healthcheck skips the API ping when the api worker is
			// excluded (this container), so it works for both server flavors.
			// CMD-SHELL form: nerdctl does not support CMD exec form.
			healthcheck: {
				test:         "immich-healthcheck"
				interval:     "10s"
				timeout:      "5s"
				retries:      3
				start_period: "5m"
			}
		} & _transcoding & _rootless
	}

	"\(values.prefix)machine-learning": {
		container_name: "\(values.prefix)machine_learning"
		image:          _mlImage
		restart:        "unless-stopped"
		volumes:        ["model-cache:/cache", ..._mlVolumes]
		environment: {
			TZ:               values.timezone
			IMMICH_LOG_LEVEL: values.log_level
		}
		// Explicit test (the image's own healthcheck.py): podman-compose does
		// not inherit image HEALTHCHECKs. The image ships no start_period, so
		// model loading would be marked unhealthy under default retries.
		healthcheck: {
			test:         "python3 healthcheck.py"
			interval:     "30s"
			timeout:      "5s"
			retries:      5
			start_period: "10m"
		}
	} & _mlAccel & _rootless

	"\(values.prefix)redis": vk.tags."v9" & {
		container_name: "\(values.prefix)redis"
		restart:        "unless-stopped"
	} & _rootless

	"\(values.prefix)database": {
		container_name: "\(values.prefix)postgres"
		image:          "ghcr.io/immich-app/postgres:19-vectorchord1.5.0"
		restart:        "unless-stopped"
		environment: {
			POSTGRES_PASSWORD_FILE: "/run/secrets/db_password"
			POSTGRES_USER:          values.db.user
			POSTGRES_DB:            values.db.name
			POSTGRES_INITDB_ARGS:   "--data-checksums"
			DB_STORAGE_TYPE:        values.db.storage_type
		}
		secrets:  ["db_password"]
		volumes:  [_postgresMount]
		shm_size: "128mb"
		// Use the image's built-in healthcheck (upstream: disable: false).
		// The postgres image ships no HEALTHCHECK, and podman-compose does not
		// inherit image healthchecks anyway - explicit test required.
		healthcheck: {
			test:         "pg_isready -U $${POSTGRES_USER} -d $${POSTGRES_DB}"
			interval:     "10s"
			timeout:      "5s"
			retries:      5
			start_period: "1m"
		}
	} & _rootless

	// Prometheus scraping the API and microservices metrics endpoints
	// (docker/prometheus.yml).
	if values.monitoring {
		"\(values.prefix)prometheus": {
			container_name: "\(values.prefix)prometheus"
			image:          "docker.io/prom/prometheus:v3.13.6"
			restart:        "unless-stopped"
			(pt.#Publish & {s: values.ports.prometheus}).out
			volumes: ["prometheus:/prometheus"]
			configs: [{source: "\(values.prefix)prometheus", target: "/etc/prometheus/prometheus.yml"}]
		}
	}
}

// Prometheus scrape config (docker/prometheus.yml): the microservices
// metrics endpoint only exists when the worker container is enabled.
_prometheusConfig: string
if values.microservices {
	_prometheusConfig: """
		global:
		  scrape_interval:     15s
		  evaluation_interval: 15s

		scrape_configs:
		  - job_name: immich_api
		    static_configs:
		      - targets: ['\(values.prefix)server:8081']

		  - job_name: immich_microservices
		    static_configs:
		      - targets: ['\(values.prefix)microservices:8082']
		"""
}
if !values.microservices {
	_prometheusConfig: """
		global:
		  scrape_interval:     15s
		  evaluation_interval: 15s

		scrape_configs:
		  - job_name: immich_api
		    static_configs:
		      - targets: ['\(values.prefix)server:8081']
		"""
}

configs: {
	if values.monitoring {
		"\(values.prefix)prometheus": content: _prometheusConfig
	}
}

networks: {
	if values.network.external == "" {
		default: {}
	}
	if values.network.external != "" {
		default: {
			external: true
			name:     values.network.external
		}
	}
	if values.network.external == "" && values.network.subnet != "" && values.network.gateway != "" {
		default: (net.#Network & {s: values.network}).out
	}
}

volumes: {
	if values.storage.library == "" {
		library: {}
	}
	"model-cache": {}
	if values.storage.postgres == "" {
		postgres: {}
	}
	if values.monitoring {
		prometheus: {}
	}
}
