package postgres

#Service: {
	image:       *"docker.io/library/postgres:18.7-alpine3.24" | string
	restart:     *"always" | string
	stop_signal: *"SIGINT" | string
	healthcheck: {
		test:         *["CMD-SHELL", "pg_isready -U $${POSTGRES_USER:-postgres} -d $${POSTGRES_DB:-postgres}"] | [...string]
		interval:     *"2s" | string
		timeout:      *"10s" | string
		retries:      *5 | int
		start_period: *"2s" | string
	}
	...
}
