// The seasons as the land feels them (daylight.gd, season()). Height, the way a slope faces and the damp of the ground decide when
// each place turns: snow comes down from the peaks and lingers on slopes that face north, leaves turn first on the heights, the south
// faces dry out first in summer, and the hollows stay green longest.
global uniform vec4 season_look;    // winter's advance, spring green, summer drought, autumn
global uniform vec4 relief;         // sea level, metres from there to the highest ground, snowfall of the climate, aridity

float rise01(float y) { return clamp((y - relief.x) / relief.y, 0.0, 1.0); }

// 0 bare ground .. 1 deep snow. `north` is how far the surface leans north (-z), -1 to 1.
float snow_line(float y, float north) {
	float cold = season_look.x;
	return relief.z * smoothstep(0.0, 0.55, cold * 1.5 - 0.72 + rise01(y) * 0.72 * smoothstep(0.0, 0.25, cold) + north * 0.45 * (1.0 - cold * 0.6));
}
// How far the leaves have turned at this height; `own` (0..1) lets one tree run ahead of the next.
float leaf_season(float y, float own) {
	return smoothstep(0.0, 1.0, season_look.w * 1.9 - 0.5 - 0.35 * own + 0.45 * rise01(y)) * step(0.001, season_look.w) * (0.25 + 0.75 * relief.z);
}
// Added to a meadow's dryness: spring greens the damp low ground most, drought bleaches the slopes that face the midday sun.
float meadow_season(float y, float north, float damp) {
	float h = rise01(y);
	return -0.36 * season_look.y * (0.55 + 0.45 * damp) * (1.0 - 0.45 * h)
		+ season_look.z * (0.13 - 0.42 * north - 0.17 * damp)
		+ season_look.w * 0.12;
}
