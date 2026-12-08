package mariadb

#Service: {
	image:   *"docker.io/library/mariadb:13.1.2-resolute" | string
	restart: *"always" | string
	healthcheck: {
		test:         *["CMD", "healthcheck.sh", "--connect", "--innodb_initialized"] | [...string]
		interval:     *"10s" | string
		timeout:      *"5s" | string
		retries:      *12 | int
		start_period: *"60s" | string
	}
	...
}
