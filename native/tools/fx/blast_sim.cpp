// Explosions simulated and filmed for the game (godot/assets/art/fx/fx_sim_*.png): a small fluid solver (hot gas, soot and
// earth in a box of air) with a volume renderer. See make_blast_films.py, which builds and runs it.
//   blast_sim <kind> <grid> <cell pixels> <out.rgba> [seed] [volume]
// (with `volume`: 32 moments as bodies of cells^3, see body(), and their boxes on the standard output)
// Writes 64 frames of size^2 RGBA8, one after another:
//   R  how bright the smoke is with the sun on the left     B  the same with the sun on the right (both square-rooted)
//   G  how brightly it burns (square-rooted)                A  how much it hides
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <string>
#include <vector>
using namespace std;
typedef vector<float> Grid;

int N, M;            // cells to a side of the box; M = N*N*N
float H;             // side of a cell (the box is 1 wide, deep and high)
struct V3 { float x, y, z; };
V3 operator+(V3 a, V3 b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
V3 operator*(V3 a, float k) { return {a.x * k, a.y * k, a.z * k}; }
float len(V3 a) { return sqrtf(a.x * a.x + a.y * a.y + a.z * a.z); }
inline int at(int i, int j, int k) { return i + N * (j + N * k); }

inline float tri(const Grid& g, float x, float y, float z) {   // in cells
	x = min(max(x, 0.f), N - 1.001f); y = min(max(y, 0.f), N - 1.001f); z = min(max(z, 0.f), N - 1.001f);
	int i = int(x), j = int(y), k = int(z);
	float a = x - i, b = y - j, c = z - k;
	int q = at(i, j, k);
	const float* p = &g[q];
	int J = N, K = N * N;
	float e = (p[0] * (1 - a) + p[1] * a) * (1 - b) + (p[J] * (1 - a) + p[J + 1] * a) * b;
	float f = (p[K] * (1 - a) + p[K + 1] * a) * (1 - b) + (p[K + J] * (1 - a) + p[K + J + 1] * a) * b;
	return e * (1 - c) + f * c;
}

// A cheap lattice noise, -1..1.
inline float hashf(int x, int y, int z) { unsigned h = x * 374761393u + y * 668265263u + z * 2147483647u; h = (h ^ (h >> 13)) * 1274126177u; return ((h ^ (h >> 16)) & 0xffff) / 32767.5f - 1.f; }
float noise(float x, float y, float z) {
	int i = floorf(x), j = floorf(y), k = floorf(z);
	float a = x - i, b = y - j, c = z - k;
	a = a * a * (3 - 2 * a); b = b * b * (3 - 2 * b); c = c * c * (3 - 2 * c);
	float r = 0;
	for (int q = 0; q < 8; q++) r += hashf(i + (q & 1), j + (q >> 1 & 1), k + (q >> 2)) * ((q & 1) ? a : 1 - a) * ((q >> 1 & 1) ? b : 1 - b) * ((q >> 2) ? c : 1 - c);
	return r;
}
float fbm(V3 p, int oct) { float s = 0, w = 1, t = 0; for (int o = 0; o < oct; o++) { s += w * noise(p.x, p.y, p.z); t += w; w *= 0.55f; p = p * 2.03f; } return s / t; }

Grid U, V, W, P, D, soot, earth, heat, T1, T2, T3;   // velocity on the faces of the cells; pressure; swelling; what fills it

inline V3 vel(float x, float y, float z) { return {tri(U, x + .5f, y, z), tri(V, x, y + .5f, z), tri(W, x, y, z + .5f)}; }

void advect(Grid& g, float ox, float oy, float oz, float dt, bool sharp, float keep = 1) {
	float s = dt / H;
	auto back = [&](const Grid& src, float x, float y, float z, float s) {
		V3 v = vel(x, y, z);
		V3 m = vel(x - .5f * s * v.x, y - .5f * s * v.y, z - .5f * s * v.z);
		return V3{x - s * m.x, y - s * m.y, z - s * m.z};
	};
	#pragma omp parallel for collapse(2) schedule(static)
	for (int k = 0; k < N; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) {
		V3 q = back(g, i + ox, j + oy, k + oz, s);
		T1[at(i, j, k)] = tri(g, q.x - ox, q.y - oy, q.z - oz);
	}
	if (!sharp) { T2 = T1; }
	else {
		#pragma omp parallel for collapse(2) schedule(static)
		for (int k = 0; k < N; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) {
			int c = at(i, j, k);
			V3 f = back(T1, i + ox, j + oy, k + oz, -s);
			float again = tri(T1, f.x - ox, f.y - oy, f.z - oz);
			float v = T1[c] + .5f * (g[c] - again);
			V3 q = back(g, i + ox, j + oy, k + oz, s);
			int a = min(max(int(q.x - ox), 0), N - 2), b = min(max(int(q.y - oy), 0), N - 2), d = min(max(int(q.z - oz), 0), N - 2);
			float lo = 1e9, hi = -1e9;
			for (int e = 0; e < 8; e++) { float w = g[at(a + (e & 1), b + (e >> 1 & 1), d + (e >> 2))]; lo = min(lo, w); hi = max(hi, w); }
			T2[c] = keep * min(max(v, lo), hi) + (1 - keep) * T1[c];
		}
	}
}

// How far the air at each place has come since the last moment was kept, in widths of the box: with it the shader carries the
// smoke from one moment to the next instead of fading one picture into another.
Grid came[3];
void track(float dt) {
	static Grid old[3];
	for (int d = 0; d < 3; d++) old[d] = came[d];
	#pragma omp parallel for collapse(2) schedule(static)
	for (int k = 0; k < N; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) {
		float s = dt / H; V3 v = vel(i, j, k); v = vel(i - .5f * s * v.x, j - .5f * s * v.y, k - .5f * s * v.z);
		float x = i - s * v.x, y = j - s * v.y, z = k - s * v.z; int c = at(i, j, k);
		came[0][c] = tri(old[0], x, y, z) + v.x * dt; came[1][c] = tri(old[1], x, y, z) + v.y * dt; came[2][c] = tri(old[2], x, y, z) + v.z * dt;
	}
}

void project(float dt, bool ground, int sweeps) {
	#pragma omp parallel for
	for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) if (ground) W[at(i, j, 0)] = 0;
	Grid& div = T3;
	#pragma omp parallel for collapse(2)
	for (int k = 0; k < N; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) {
		int c = at(i, j, k);
		float r = (i + 1 < N ? U[c + 1] : U[c]) - U[c] + (j + 1 < N ? V[c + N] : V[c]) - V[c] + (k + 1 < N ? W[c + N * N] : W[c]) - W[c];
		div[c] = r * H - D[c] * H * H;
	}
	float om = 1.8f;
	for (int s = 0; s < sweeps; s++) for (int col = 0; col < 2; col++)
		#pragma omp parallel for collapse(2)
		for (int k = 0; k < N; k++) for (int j = 0; j < N; j++) for (int i = (j + k + col) & 1; i < N; i += 2) {
			int c = at(i, j, k);
			float sum = 0; int n = 6;
			if (i > 0) sum += P[c - 1]; if (i < N - 1) sum += P[c + 1];
			if (j > 0) sum += P[c - N]; if (j < N - 1) sum += P[c + N];
			if (k > 0) sum += P[c - N * N]; else if (ground) n = 5;
			if (k < N - 1) sum += P[c + N * N];
			P[c] += (s + 8 < sweeps ? om : 1.f) * ((sum - div[c]) / n - P[c]);
		}
	#pragma omp parallel for collapse(2)
	for (int k = 0; k < N; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) {
		int c = at(i, j, k);
		U[c] -= (P[c] - (i ? P[c - 1] : 0)) / H;
		V[c] -= (P[c] - (j ? P[c - N] : 0)) / H;
		if (k) W[c] -= (P[c] - P[c - N * N]) / H; else if (!ground) W[c] -= P[c] / H;
	}
}

// The curl the grid has smoothed away is put back, so that the smoke keeps rolling.
void swirl(float eps, float dt) {
	Grid &cx = T1, &cy = T2, &cz = T3;
	static Grid mag, push[3]; mag.assign(M, 0.f); for (auto& g : push) g.assign(M, 0.f);
	auto uc = [&](int c) { return U[c]; };
	#pragma omp parallel for collapse(2)
	for (int k = 1; k < N - 1; k++) for (int j = 1; j < N - 1; j++) for (int i = 1; i < N - 1; i++) {
		int c = at(i, j, k), Y = N, Z = N * N;
		cx[c] = (W[c + Y] - W[c - Y] - V[c + Z] + V[c - Z]) * .5f / H;
		cy[c] = (uc(c + Z) - uc(c - Z) - W[c + 1] + W[c - 1]) * .5f / H;
		cz[c] = (V[c + 1] - V[c - 1] - U[c + Y] + U[c - Y]) * .5f / H;
		mag[c] = sqrtf(cx[c] * cx[c] + cy[c] * cy[c] + cz[c] * cz[c]);
	}
	#pragma omp parallel for collapse(2)
	for (int k = 2; k < N - 2; k++) for (int j = 2; j < N - 2; j++) for (int i = 2; i < N - 2; i++) {
		int c = at(i, j, k), Y = N, Z = N * N;
		if (soot[c] + earth[c] + heat[c] < .01f) continue;
		float gx = mag[c + 1] - mag[c - 1], gy = mag[c + Y] - mag[c - Y], gz = mag[c + Z] - mag[c - Z];
		float l = 1.f / (sqrtf(gx * gx + gy * gy + gz * gz) + 1e-5f), e = eps * H * dt;
		gx *= l; gy *= l; gz *= l;
		push[0][c] = e * (gy * cz[c] - gz * cy[c]);
		push[1][c] = e * (gz * cx[c] - gx * cz[c]);
		push[2][c] = e * (gx * cy[c] - gy * cx[c]);
	}
	// (central differences see only every other cell: without this the force combs the smoke into threads one cell wide)
	const int step[3] = {1, N, N * N};
	for (auto& g : push) for (int d : step) {
		#pragma omp parallel for
		for (int c = d; c < M - d; c++) mag[c] = .5f * g[c] + .25f * (g[c - d] + g[c + d]);
		g.swap(mag);
	}
	#pragma omp parallel for collapse(2)
	for (int k = 1; k < N; k++) for (int j = 1; j < N; j++) for (int i = 1; i < N; i++) {   // (from the cells' middles to their faces)
		int c = at(i, j, k);
		U[c] += .5f * (push[0][c] + push[0][c - 1]); V[c] += .5f * (push[1][c] + push[1][c - N]); W[c] += .5f * (push[2][c] + push[2][c - N * N]);
	}
}

// A lump thrown out of the burst: it drags dust, soot or fire along its way and slows in the air.
struct Jet { V3 from, v; float drag, r, life, soot, earth, heat, wait; };
struct Kind {
	bool ground = true; float seconds = 3, ease = 1.9f, anchor = .2f, pitch = 38, span = 1.12f;
	float core = .05f, coreHeat = 1, coreSoot = 1, coreEarth = 0, swell = 0, swellFor = .06f;
	float lift = 1.5f, cool = 2, weight = .1f, eps = 20, thin = .25f, slow = .3f, turb = 0;
	float burnSoot = 0;           // soot left where the fire goes out
	float feed = 0, feedFor = 0, feedSoot = 0, feedR = .04f;   // a fire that goes on burning at the foot
	float dense = 60; float glow = 1;
	vector<Jet> jets;
};

mt19937 rng(5);
float rnd(float a, float b) { return a + (b - a) * (rng() / 4294967296.f); }
void jets(Kind& k, int n, float lo, float hi, float v0, float v1, float drag, float r, float life, float soot, float earth, float heat, V3 from) {
	for (int i = 0; i < n; i++) {   // lo..hi: degrees above the ground
		float a = (i + rnd(0, 1)) / n * 6.2832f * 3.f, e = rnd(lo, hi) * .01745f, v = v0 + (v1 - v0) * powf(rnd(0, 1), 1.6f);
		float m = rnd(.6f, 1.3f);
		k.jets.push_back({from, V3{cosf(a) * cosf(e), sinf(a) * cosf(e), sinf(e)} * v, drag * rnd(.8f, 1.2f), r * m, life * rnd(.6f, 1.2f), soot, earth, heat, 0});
	}
}

Kind make(const string& name) {
	Kind k; V3 o{.5f, .5f, .012f};
	if (name == "he") {              // high explosive in the ground: a blink of fire, earth and dark smoke torn out in fingers
		k.seconds = 5; k.core = .06f; k.coreHeat = 1.7f; k.coreSoot = 1; k.coreEarth = .7f; k.swell = 30; k.swellFor = .06f; k.cool = 7.5f; k.lift = .7f; k.burnSoot = .8f; k.weight = .07f; k.thin = .16f; k.slow = .4f; k.dense = 95;
		jets(k, 40, 38, 89, .8f, 4.4f, 6.5f, .016f, .30f, .7f, .7f, .5f, o);
		jets(k, 34, 10, 45, .8f, 3.0f, 7.f, .015f, .24f, .15f, 1.0f, .1f, o);
		jets(k, 26, 1, 7, .9f, 2.2f, 5.5f, .018f, .35f, 0, .6f, 0, o);
	} else if (name == "fuel") {     // burning fuel: a ball of fire that rolls up into black smoke
		k.seconds = 5; k.core = .055f; k.coreHeat = 2.2f; k.coreSoot = 1.0f; k.swell = 30; k.swellFor = .09f; k.cool = 1.2f; k.lift = 1.1f; k.slow = .45f; k.burnSoot = 1.2f; k.eps = 18; k.thin = .14f; k.dense = 95; k.anchor = .16f;
		jets(k, 34, 15, 88, .6f, 2.3f, 5.f, .022f, .32f, .8f, 0, 1.7f, o);
		jets(k, 18, 1, 8, .7f, 1.5f, 5.f, .02f, .35f, .1f, .45f, .2f, o);
	} else if (name == "air") {      // a burst in the air: a flash, a torn black star of smoke that hangs
		k.ground = false; k.seconds = 4.5f; k.anchor = .5f; k.core = .05f; k.coreHeat = 1.9f; k.coreSoot = 1.2f; k.swell = 30; k.swellFor = .06f; k.cool = 5.5f; k.lift = .3f; k.burnSoot = .8f; k.thin = .2f; k.slow = .6f; k.dense = 85; k.span = .95f; o.z = .5f;
		jets(k, 70, -80, 80, .7f, 3.3f, 7.f, .017f, .26f, .9f, 0, .9f, o);
	} else if (name == "dust") {     // a small strike: a spurt of dry earth
		k.seconds = 3; k.core = .035f; k.coreHeat = .7f; k.coreSoot = .1f; k.coreEarth = 1; k.swell = 20; k.swellFor = .05f; k.cool = 14; k.lift = .15f; k.weight = .22f; k.thin = .4f; k.slow = .5f; k.dense = 60; k.span = 1;
		jets(k, 40, 40, 89, .8f, 4.0f, 6.f, .015f, .27f, .05f, .9f, 0, o);
		jets(k, 26, 3, 40, .6f, 2.3f, 6.f, .015f, .25f, 0, .8f, 0, o);
	} else if (name == "column") {   // the dark column that stands over a fire
		k.seconds = 7; k.ease = 1.25f; k.core = 0; k.lift = 3.2f; k.cool = 1.5f; k.feed = 1; k.feedFor = 4.2f; k.feedSoot = 1; k.feedR = .06f; k.thin = .12f; k.dense = 75; k.anchor = .1f; k.pitch = 28; k.burnSoot = .4f; k.glow = 0; k.turb = 1.0f; k.slow = .7f;
	}
	return k;
}

struct Shot { int size; vector<unsigned char> px; };

// The same burst as a body and not a picture: R^3 cells of the box that just holds it at this moment, RGBA8, x then y then z (up):
//   R  how thick it is (square root of its extinction / SOLID)    G  fire and the glow it throws into the smoke around it (square root of half)
//   B  the share of earth in it                                   A  how much of the sky's light comes down to it
// `boxes` gets half the box's width, its floor and its ceiling, in widths of the whole simulation.
const float SOLID = 160;
void body(const Kind& K, int R, float fade, vector<unsigned char>& out, vector<float>& boxes) {
	static Grid thick, down, glow, soft; thick.resize(M); down.assign(M, 0); glow.resize(M); soft.resize(M);
	#pragma omp parallel for collapse(2)
	for (int k = 0; k < N; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) {
		int c = at(i, j, k); float x = (i + .5f) * H, y = (j + .5f) * H, z = (k + .5f) * H;
		float edge = min(1.f, min(min(x, 1 - x), min(min(y, 1 - y), K.ground ? 1 - z : min(z, 1 - z))) * 14.f);
		thick[c] = (soot[c] + earth[c] * .8f) * edge * fade; glow[c] = max(heat[c] - .22f, 0.f) * edge * fade;
	}
	soft = glow;
	for (int pass = 0; pass < 3; pass++) for (int d : {1, N, N * N}) {   // a wide soft glow
		static Grid tmp; tmp.resize(M);
		#pragma omp parallel for
		for (int c = 0; c < M; c++) { float s = 0; for (int o = -3; o <= 3; o++) { int q = c + o * d; if (q >= 0 && q < M) s += soft[q]; } tmp[c] = s / 7; }
		soft.swap(tmp);
	}
	#pragma omp parallel for collapse(2)
	for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) for (int k = N - 2; k >= 0; k--) down[at(i, j, k)] = down[at(i, j, k + 1)] + thick[at(i, j, k + 1)] * K.dense * H;
	for (int pass = 0; pass < 2; pass++) for (int d : {1, N}) {          // (the sky is wide: its light comes in from the sides too)
		static Grid tmp; tmp.resize(M);
		#pragma omp parallel for
		for (int c = 0; c < M; c++) { float s = 0; for (int o = -2; o <= 2; o++) { int q = min(max(c + o * d, 0), M - 1); s += down[q]; } tmp[c] = s / 5; }
		down.swap(tmp);
	}
	float half = .02f, lo = 1, hi = .02f;
	for (int k = 0; k < N; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) {
		int c = at(i, j, k);
		if (thick[c] * K.dense < 1.2f && glow[c] < .05f) continue;
		half = max(half, max(fabsf((i + .5f) * H - .5f), fabsf((j + .5f) * H - .5f)) + H); lo = min(lo, k * H - H); hi = max(hi, (k + 2) * H);
	}
	if (K.ground) lo = 0; else if (lo > hi) lo = 0;
	boxes.insert(boxes.end(), {half, lo, hi});
	size_t base = out.size(); out.resize(base + R * R * R * 4);
	int S = 2;
	#pragma omp parallel for collapse(2)
	for (int k = 0; k < R; k++) for (int j = 0; j < R; j++) for (int i = 0; i < R; i++) {
		float d = 0, f = 0, e = 0, a = 0, w = 0;
		for (int q = 0; q < S * S * S; q++) {
			float x = (i + (q % S + .5f) / S) / R * 2 * half + .5f - half, y = (j + (q / S % S + .5f) / S) / R * 2 * half + .5f - half, z = lo + (k + (q / S / S + .5f) / S) / R * (hi - lo);
			x = x / H - .5f; y = y / H - .5f; z = z / H - .5f;
			float th = tri(thick, x, y, z);
			d += th; f += tri(glow, x, y, z) + .22f * tri(soft, x, y, z); a += tri(down, x, y, z);
			e += min(tri(earth, x, y, z) * .8f * fade, th); w += th;
		}
		float n = S * S * S; d = d / n * K.dense; f /= n; a /= n;
		unsigned char* px = &out[base + 4 * (i + R * (j + R * size_t(k)))];
		auto b8 = [](float v) { return (unsigned char)(min(max(v, 0.f), 1.f) * 255 + .5f); };
		bool rim = i == 0 || j == 0 || i == R - 1 || j == R - 1 || k == R - 1 || (k == 0 && !K.ground);
		if (d < .25f || rim) d = 0;
		px[0] = b8(sqrtf(d / SOLID)); px[1] = rim ? 0 : b8(sqrtf(f * .5f * min(K.glow, 1.f))); px[2] = b8(w > 1e-4f ? e / w : .5f); px[3] = b8(expf(-.45f * a));
		if (d == 0 && px[1] < 3) { px[1] = 0; px[2] = 128; px[3] = 255; }
	}
}

// The way each place has come since the moment before (came[], x, y, up), F^3 cells of the same box, RGB8 + 255: half + half the
// signed root of the way over the longest way, which goes to `boxes`.
void flow(int F, vector<unsigned char>& out, vector<float>& boxes) {
	float half = boxes[boxes.size() - 3], lo = boxes[boxes.size() - 2], hi = boxes[boxes.size() - 1], most = 1e-4f;
	vector<float> way(F * F * F * 3);
	#pragma omp parallel for collapse(2)
	for (int k = 0; k < F; k++) for (int j = 0; j < F; j++) for (int i = 0; i < F; i++) for (int d = 0; d < 3; d++) {
		float sum = 0;
		for (int q = 0; q < 8; q++) sum += tri(came[d], ((i + .25f + .5f * (q & 1)) / F * 2 * half + .5f - half) / H - .5f, ((j + .25f + .5f * (q >> 1 & 1)) / F * 2 * half + .5f - half) / H - .5f, (lo + (k + .25f + .5f * (q >> 2)) / F * (hi - lo)) / H - .5f);
		way[(i + F * (j + F * k)) * 3 + d] = sum / 8;
	}
	for (float v : way) most = max(most, fabsf(v));
	size_t base = out.size(); out.resize(base + F * F * F * 4);
	for (int c = 0; c < F * F * F; c++) {
		for (int d = 0; d < 3; d++) { float v = way[c * 3 + d] / most; out[base + c * 4 + d] = (unsigned char)(127.5f + 127.5f * copysignf(sqrtf(fabsf(v)), v) + .5f); }
		out[base + c * 4 + 3] = 255;
	}
	boxes.push_back(most);
}

void film(const Kind& K, int size, float fade, vector<unsigned char>& out) {
	// Light: how much of the sun (from the left, from the right) and of the sky reaches each place.
	int L = N / 2;
	static Grid lit[3];
	float p = K.pitch * .01745f;
	V3 right{1, 0, 0}, view{0, cosf(p), -sinf(p)}, up{0, sinf(p), cosf(p)};
	V3 suns[3] = {{-.68f, -.30f, .67f}, {.68f, -.30f, .67f}, {0, -.1f, .99f}};
	float dense = K.dense;
	static Grid thick; thick.resize(M);
	#pragma omp parallel for
	for (int c = 0; c < M; c++) thick[c] = soot[c] + earth[c] * .8f;
	for (int s = 0; s < 3; s++) {
		lit[s].assign(M, 1.f);
		static Grid small; small.assign(L * L * L, 1.f);
		#pragma omp parallel for collapse(2) schedule(dynamic, 8)
		for (int k = 0; k < L; k++) for (int j = 0; j < L; j++) for (int i = 0; i < L; i++) {
			float x = i * 2 + .5f, y = j * 2 + .5f, z = k * 2 + .5f, sum = 0, st = 1.6f;
			for (int q = 0; q < N; q++) {
				x += suns[s].x * st; y += suns[s].y * st; z += suns[s].z * st;
				if (x < 0 || y < 0 || z < 0 || x > N - 1 || y > N - 1 || z > N - 1) break;
				sum += tri(thick, x, y, z) * st;
				if (sum * dense * H > 14) break;
			}
			small[i + L * (j + L * k)] = sum * dense * H;
		}
		#pragma omp parallel for collapse(2)
		for (int k = 0; k < N; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) {
			float x = min(max(i * .5f - .25f, 0.f), L - 1.001f), y = min(max(j * .5f - .25f, 0.f), L - 1.001f), z = min(max(k * .5f - .25f, 0.f), L - 1.001f);
			int a = x, b = y, c = z; float fa = x - a, fb = y - b, fc = z - c, r = 0;
			for (int e = 0; e < 8; e++) r += small[a + (e & 1) + L * (b + (e >> 1 & 1) + L * (c + (e >> 2)))] * ((e & 1) ? fa : 1 - fa) * ((e >> 1 & 1) ? fb : 1 - fb) * ((e >> 2) ? fc : 1 - fc);
			lit[s][at(i, j, k)] = r;
		}
	}
	size_t base = out.size();
	out.resize(base + size * size * 4);
	#pragma omp parallel for schedule(dynamic, 4)
	for (int py = 0; py < size; py++) for (int px = 0; px < size; px++) {
		float r = 0, g = 0, b = 0, open = 1;
		for (int aa = 0; aa < 2; aa++) {
			float sx = ((px + .25f + .5f * aa) / size - .5f) * K.span, sy = ((size - 1 - py + .25f + .5f * aa) / size - K.anchor) * K.span;
			V3 o = V3{.5f, .5f, K.ground ? 0.f : .5f} + right * sx + up * sy;
			float t = -1.1f, seen = 1, st = H * .8f, R = 0, G = 0, B = 0;
			for (; t < 1.1f; t += st) {
				V3 q = o + view * t;
				if (q.x < 0 || q.y < 0 || q.z < 0 || q.x > 1 || q.y > 1 || q.z > 1) continue;
				float x = q.x / H - .5f, y = q.y / H - .5f, z = q.z / H - .5f;
				float th = tri(thick, x, y, z), ht = tri(heat, x, y, z);
				if (th < .003f && ht < .05f) continue;
				float edge = min(1.f, min(min(q.x, 1 - q.x), min(min(q.y, 1 - q.y), 1 - q.z)) * 14.f);
				th *= edge; ht *= edge;
				float fire = max(ht - .22f, 0.f);
				float a = 1 - expf(-(th * dense + fire * dense * .35f) * st);
				float dirt = tri(earth, x, y, z) * .8f / max(th, .001f), alb = .42f + .58f * min(dirt, 1.f);
				float sky = expf(-.45f * tri(lit[2], x, y, z));
				float l0 = tri(lit[0], x, y, z), l1 = tri(lit[1], x, y, z);
				auto sun = [](float d) { return .62f * expf(-d) + .30f * expf(-.28f * d) + .08f * expf(-.06f * d); };
				R += seen * a * alb * (.78f * sun(l0) + .30f * sky);
				B += seen * a * alb * (.78f * sun(l1) + .30f * sky);
				G += seen * a * fire * fire * 1.6f * K.glow;
				seen *= 1 - a;
				if (seen < .004f) break;
			}
			r += R * .5f; g += G * .5f; b += B * .5f; open -= (1 - seen) * .5f;
		}
		float a = 1 - open;
		float k = a > .002f ? 1 / a : 0;
		float w = min(1.f, min(min(px, size - 1 - px), min(py, size - 1 - py)) / (size * .03f));
		unsigned char* o = &out[base + (py * size + px) * 4];
		auto enc = [](float v) { return (unsigned char)(min(max(sqrtf(max(v, 0.f)), 0.f), 1.f) * 255 + .5f); };
		o[0] = enc(r * k); o[1] = enc(g * k); o[2] = enc(b * k);
		o[3] = (unsigned char)(min(max((a - (1 - fade) * .15f) * fade, 0.f), 1.f) * w * 255 + .5f);
	}
}

int main(int argc, char** argv) {
	string name = argv[1]; N = atoi(argv[2]); int size = atoi(argv[3]); M = N * N * N; H = 1.f / N;
	int seed = argc > 5 ? atoi(argv[5]) : 5; rng.seed(seed);
	bool volume = argc > 6 && string(argv[6]) == "volume"; vector<float> boxes;
	Kind K = make(name);
	V3 foot{.5f, .5f, .012f};
	if (volume && name == "he") {   // an artillery shell in the ground: a blink of fire, then earth and dark smoke thrown up in tall fingers that fall back
		K.jets.clear(); K.coreSoot = 1.2f; K.coreHeat = 2.6f; K.cool = 5.f; K.swellFor = .07f; K.lift = 1.1f; K.weight = .09f; K.coreEarth = 1.0f; K.eps = 30; K.dense = 125;
		jets(K, 30, 48, 89, 2.4f, 5.6f, 6.4f, .0135f, .30f, .25f, 1.3f, .35f, foot);
		jets(K, 34, 14, 56, 1.8f, 4.6f, 7.f, .0125f, .26f, .2f, 1.3f, .3f, foot);
		jets(K, 30, 1, 8, .8f, 2.4f, 5.f, .022f, .38f, 0, .5f, 0, foot);
	} else if (volume && name == "shell") {   // a tank's shell: a hard flash low over the ground, a torn dark puff, dust driven flat
		K = make("he"); K.jets.clear(); K.seconds = 3.6f; K.core = .055f; K.coreSoot = 1.1f; K.coreEarth = .6f; K.coreHeat = 3.0f; K.cool = 3.8f; K.swell = 34; K.lift = 1.1f; K.weight = .08f; K.thin = .24f; K.eps = 30; K.dense = 120;
		jets(K, 26, 12, 80, 1.6f, 4.6f, 7.4f, .0135f, .22f, .5f, .8f, 1.6f, foot);
		jets(K, 22, 20, 88, 1.4f, 4.2f, 6.6f, .0125f, .26f, .2f, 1.2f, .2f, foot);
		jets(K, 36, 1, 6, 1.0f, 3.2f, 5.5f, .019f, .34f, 0, .45f, 0, foot);
	} else if (volume && name == "missile") { // a shaped charge and what is left of its fuel: a round ball of fire that rolls into black smoke
		K = make("fuel"); K.jets.clear(); K.seconds = 4.4f; K.core = .062f; K.coreHeat = 2.7f; K.coreSoot = .8f; K.cool = 1.9f; K.lift = 1.5f; K.burnSoot = 1.3f; K.eps = 26; K.swell = 34; K.swellFor = .08f;
		jets(K, 20, 10, 88, .8f, 3.4f, 5.6f, .022f, .28f, .7f, 0, 1.9f, foot);
		jets(K, 30, 1, 7, .8f, 2.4f, 5.f, .02f, .36f, .05f, .5f, .1f, foot);
	} else if (volume && name == "bomb") {    // a heavy bomb: fire that swallows itself, a wall of earth, a column that goes on climbing
		K.jets.clear(); K.seconds = 7; K.core = .07f; K.coreHeat = 3.2f; K.coreSoot = 1.3f; K.coreEarth = .8f; K.cool = 1.9f; K.swell = 36; K.swellFor = .1f; K.lift = 1.6f; K.weight = .08f; K.burnSoot = 1.1f; K.thin = .11f; K.eps = 30; K.dense = 125;
		jets(K, 30, 45, 89, 2.2f, 5.8f, 5.6f, .017f, .38f, .4f, 1.3f, .7f, foot);
		jets(K, 30, 10, 52, 1.6f, 4.8f, 6.2f, .016f, .32f, .5f, .7f, 1.9f, foot);
		jets(K, 40, 1, 7, 1.1f, 3.3f, 4.6f, .026f, .5f, 0, .6f, 0, foot);
	} else if (volume && name == "grenade") { // a hand grenade: a spark of fire, a pale grey ball with fine spokes, gone in two seconds
		K = make("dust"); K.jets.clear(); K.seconds = 2.6f; K.core = .042f; K.coreHeat = 2.0f; K.cool = 11; K.coreSoot = .8f; K.coreEarth = .25f; K.swell = 30; K.swellFor = .05f; K.weight = .05f; K.lift = .5f; K.thin = .5f; K.dense = 60; K.eps = 24;
		jets(K, 34, 5, 85, 1.4f, 4.4f, 8.f, .012f, .2f, .7f, .2f, .5f, foot);
		jets(K, 26, 1, 6, .7f, 2.0f, 6.f, .017f, .28f, 0, .5f, 0, foot);
	} else if (volume && name == "air") {
		K.jets.clear(); jets(K, 26, -80, 80, .6f, 3.0f, 6.5f, .028f, .27f, 1.0f, 0, 1.0f, V3{.5f, .5f, .5f});
	}
	for (Grid* g : {&U, &V, &W, &P, &D, &soot, &earth, &heat, &T1, &T2, &T3}) g->assign(M, 0.f);
	vector<unsigned char> out;
	V3 c{.5f, .5f, K.ground ? .0f : .5f};
	if (K.core > 0) {
		#pragma omp parallel for collapse(2)
		for (int k = 0; k < N; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) {
			V3 p{(i + .5f) * H, (j + .5f) * H, (k + .5f) * H}; V3 d = p + c * -1.f;
			float r = len(d) / K.core + .55f * fbm(p * 34.f + V3{float(seed), 0, 0}, 3);
			float m = min(max((1.15f - r) * 4, 0.f), 1.f);
			int q = at(i, j, k); float patch = fbm(p * 60.f + V3{7, float(seed), 3}, 3); heat[q] = m * K.coreHeat * (1 + .9f * patch); soot[q] = m * K.coreSoot * min(max(1 - 1.6f * patch, .15f), 2.f); earth[q] = m * K.coreEarth;
		}
	}
	const int FRAMES = volume ? 32 : 64; const int F = 32;
	vector<unsigned char> ways; for (auto& g : came) g.assign(M, 0.f);
	float t = 0; int f = 0, steps = 0;
	auto when = [&](int f) { return .012f + K.seconds * powf(f / (FRAMES - 1.f), K.ease); };
	while (f < FRAMES) {
		float top = 0;
		#pragma omp parallel for reduction(max : top)
		for (int q = 0; q < M; q++) top = max(top, max(fabsf(U[q]), max(fabsf(V[q]), fabsf(W[q]))));
		for (auto& j : K.jets) if (t < j.life) top = max(top, len(j.v) * expf(-j.drag * t));
		float dt = min(min(.035f, 3.f * H / max(top, .01f)), when(f) - t + 1e-5f);
		// Swelling of the hot gas.
		#pragma omp parallel for
		for (int q = 0; q < M; q++) D[q] = t < K.swellFor ? K.swell * min(heat[q], 1.f) * (1 - t / K.swellFor) * 2 : 0;
		// What the lumps drag along.
		for (auto& j : K.jets) {
			if (t > j.life) continue;
			float e0 = (1 - expf(-j.drag * t)) / j.drag, e1 = (1 - expf(-j.drag * (t + dt))) / j.drag;
			V3 a = j.from + j.v * e0, b = j.from + j.v * e1, v = j.v * expf(-j.drag * t);
			a.z = max(a.z - .5f * t * t * (K.ground ? 1.6f : .3f), .004f); b.z = max(b.z - .5f * t * t * (K.ground ? 1.6f : .3f), .004f);
			float left = 1 - t / j.life, r = j.r * (.55f + 1.2f * t / j.life);
			V3 lo{min(a.x, b.x) - r, min(a.y, b.y) - r, min(a.z, b.z) - r}, hi{max(a.x, b.x) + r, max(a.y, b.y) + r, max(a.z, b.z) + r};
			V3 ab = b + a * -1.f; float l2 = max(ab.x * ab.x + ab.y * ab.y + ab.z * ab.z, 1e-9f);
			for (int z = max(0, int(lo.z / H)); z <= min(N - 1, int(hi.z / H)); z++) for (int y = max(0, int(lo.y / H)); y <= min(N - 1, int(hi.y / H)); y++) for (int x = max(0, int(lo.x / H)); x <= min(N - 1, int(hi.x / H)); x++) {
				V3 p{(x + .5f) * H, (y + .5f) * H, (z + .5f) * H}, d = p + a * -1.f;
				float s = min(max((d.x * ab.x + d.y * ab.y + d.z * ab.z) / l2, 0.f), 1.f);
				float m = 1 - len(d + ab * -s) / r + .5f * noise(p.x * 60, p.y * 60, p.z * 60 + t * 9);
				if (m <= 0) continue;
				m = min(m * 1.6f, 1.f);
				int q = at(x, y, z);
				earth[q] = max(earth[q], j.earth * m * left); soot[q] = max(soot[q], j.soot * m * left); heat[q] = max(heat[q], j.heat * m * left * left);
				U[q] += (v.x - U[q]) * m * .7f; V[q] += (v.y - V[q]) * m * .7f; W[q] += (v.z - W[q]) * m * .7f;
			}
		}
		if (t < K.feedFor) {
			float on = min(1.f, t * 6) * min(1.f, (K.feedFor - t) * 1.2f);
			#pragma omp parallel for collapse(2)
			for (int k = 0; k < N / 10; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) {
				V3 p{(i + .5f) * H, (j + .5f) * H, (k + .5f) * H}; float r = hypotf(hypotf(p.x - .5f, p.y - .5f), p.z * 1.4f) / K.feedR;
				float m = (1.f - r + .7f * noise(p.x * 26, p.y * 26, p.z * 26 - t * 5)) * on;
				if (m <= 0) continue; m = min(m * 2, 1.f); int q = at(i, j, k);
				heat[q] = max(heat[q], K.feed * m); soot[q] = max(soot[q], K.feedSoot * m);
			}
		}
		// Hot gas rises, laden air sinks; fire cools and leaves soot; everything thins.
		#pragma omp parallel for collapse(2)
		for (int k = 1; k < N; k++) for (int j = 0; j < N; j++) for (int i = 0; i < N; i++) {
			int q = at(i, j, k), b = q - N * N;
			W[q] += dt * (K.lift * (min(heat[q], 1.5f) + min(heat[b], 1.5f)) - K.weight * (earth[q] + earth[b]) + .10f * K.lift * (min(soot[q], 1.f) + min(soot[b], 1.f)));
			if (K.turb > 0 && soot[q] > .02f) { U[q] += dt * K.turb * noise(i * H * 9, j * H * 9, k * H * 9 - t * 1.5f); V[q] += dt * K.turb * noise(i * H * 9 + 40, j * H * 9, k * H * 9 - t * 1.5f); }
		}
		swirl(K.eps, dt);
		float slow = expf(-K.slow * dt);
		#pragma omp parallel for
		for (int q = 0; q < M; q++) { U[q] *= slow; V[q] *= slow; W[q] *= slow; }
		project(dt, K.ground, steps < 8 ? 90 : 36);
		if (volume) track(dt);
		static Grid nu, nv, nw;
		advect(U, -.5f, 0, 0, dt, true, .85f); nu = T2; advect(V, 0, -.5f, 0, dt, true, .85f); nv = T2; advect(W, 0, 0, -.5f, dt, true, .85f); nw = T2;
		advect(soot, 0, 0, 0, dt, true); Grid ns = T2; advect(earth, 0, 0, 0, dt, true); Grid ne = T2; advect(heat, 0, 0, 0, dt, true); heat = T2; soot = ns; earth = ne;
		U.swap(nu); V.swap(nv); W.swap(nw);
		float thin = expf(-K.thin * dt);
		#pragma omp parallel for
		for (int q = 0; q < M; q++) {
			float h = heat[q], n = h * expf(-K.cool * dt * (.45f + .55f * min(h, 2.f)));
			soot[q] = soot[q] * thin + (h - n) * K.burnSoot * .5f; earth[q] *= thin; heat[q] = n;
		}
		t += dt; steps++;
		if (t >= when(f) - 1e-4f) {
			float u = f / (FRAMES - 1.f), fade = u < .8f ? 1 : 1 - (u - .8f) / .2f;
			if (volume) { body(K, size, fade, out, boxes); flow(F, ways, boxes); for (auto& g : came) g.assign(M, 0.f); } else film(K, size, fade, out);
			f++;
		}
	}
	FILE* o = fopen(argv[4], "wb"); fwrite(out.data(), 1, out.size(), o); fclose(o);
	if (volume) { o = fopen((string(argv[4]) + ".way").c_str(), "wb"); fwrite(ways.data(), 1, ways.size(), o); fclose(o); }
	for (float b : boxes) printf("%.5f ", b);
	fprintf(stderr, "%s: %d steps\n", name.c_str(), steps);
}
