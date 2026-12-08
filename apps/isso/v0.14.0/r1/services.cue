package isso

// The main service is named after the prefix without its trailing "-".
services: "\(_app)": {
	image:   "ghcr.io/isso-comments/isso:0.14.0"
	restart: "unless-stopped"
	ports: ["\(values.port):8080"]
	volumes: ["\(values.prefix)data:/data"]
	configs: [{
		source: "isso.cfg"
		target: "/config/isso.cfg"
	}]
	healthcheck: {
		test:     ["CMD", "wget", "-q", "--spider", "http://127.0.0.1:8080/admin/"]
		interval: "30s"
		timeout:  "10s"
		retries:  3
	}
}

configs: "isso.cfg": content: """
	[general]
	dbpath = /data/comments.db
	host =
	    \(values.host)
	public-endpoint = \(values.public_endpoint)

	[moderation]
	enabled = true

	[admin]
	enabled = true
	password = \(values.admin_password)
	"""

volumes: "\(values.prefix)data": {}
