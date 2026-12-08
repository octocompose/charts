package ociregistrycache

// Docker Hub credentials. Leave empty to pull anonymously; a token raises
// the rate limit. Sourced from the DOCKERIO_USER / DOCKERIO_TOKEN environment
// at deploy time, never stored in the chart.
secrets: {
	dockerio_user: environment: "DOCKERIO_USER"
	dockerio_token: {
		environment: "DOCKERIO_TOKEN"
		"x-octocompose": prompt: true
	}
}

services: "\(values.prefix)registry": {
	image:   values.image
	restart: "unless-stopped"
	ports: ["\(values.port):8080"]
	command: ["/ociregistry/server", "--config-file=/etc/ociregistry/config.yaml", "serve"]
	volumes: ["\(values.prefix)cache:/var/lib/ociregistry"]
	configs: [{
		source: "ociregistry"
		target: "/etc/ociregistry/config.yaml"
		uid:    "65532"
		gid:    "65532"
		mode:   "0400"
	}]
	secrets: ["dockerio_user", "dockerio_token"]
}

// https://aceeric.github.io/ociregistry/configuring-the-server/
configs: ociregistry: content: """
	port: 8080
	logLevel: \(values.log_level)
	imagePath: /var/lib/ociregistry

	registries:
	  - name: docker.io
	    auth:
	      user: ${DOCKERIO_USER:-}
	      password: ${DOCKERIO_TOKEN:-}

	pruneConfig:
	  enabled: \(values.prune.enabled)
	  type: \(values.prune.type)
	  duration: \(values.prune.duration)
	  frequency: \(values.prune.frequency)
	  count: \(values.prune.count)
	"""

volumes: "\(values.prefix)cache": {}
