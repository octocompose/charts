package aptcacherng

// The main service keeps the prefix without its trailing "-".
services: {
	"\(_app)": {
		image:      "docker.io/sameersbn/apt-cacher-ng:3.7.4-20220421"
		entrypoint: "/sbin/entrypoint.sh /usr/sbin/apt-cacher-ng AllowUserPorts=3142"
		restart:    "unless-stopped"
		ports: ["\(values.port):3142"]
		volumes: ["\(values.prefix)data:/var/cache/apt-cacher-ng"]
		configs: [{
			source: "acng.conf"
			target: "/etc/apt-cacher-ng/acng.conf"
		}]
	}
}

configs: "acng.conf": content: """
	CacheDir: /var/cache/apt-cacher-ng
	LogDir: /var/log/apt-cacher-ng
	Port: 3142
	ReportPage: acng-report.html
	ForeGround: 1
	"""

volumes: "\(values.prefix)data": {}
