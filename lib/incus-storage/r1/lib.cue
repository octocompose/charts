// Package incusstorage is the incus-storage library: the placement annotation for one
// compose volume on an Incus storage pool, with an optional size. Charts
// import it by module path, scope its use to the incus operator, and wire it
// into their own values and compose output.
package incusstorage

// #Values is the prompted pool name a chart embeds into its own values
// block; open so charts add their own fields next to it.
#Values: {
	// The Incus storage pool the chart's named volumes are placed on. The
	// pool must already exist; incus-compose does not create pools.
	// Empty means auto-detect.
	pool: *"" | string @init(prompt)
	...
}

// #Pool renders one volume's placement annotation: fill `s`, read `out`,
// and place the result under the chart's volumes.<name>. Empty fields
// render nothing, so a chart can wire it unconditionally.
#Pool: {
	s: {
		pool: *"" | string
		size: *"" | string
	}
	out: {
		if s.pool != "" {
			"x-incus-compose": {pool: s.pool}
		}
		if s.size != "" {
			"x-incus": {size: s.size}
		}
	}
}
