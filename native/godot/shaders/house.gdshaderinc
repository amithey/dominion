// Which house of a block a surface belongs to (build_homes.py writes it into the alpha of the vertex colours): 1..31, or 0
// for the ground they share and for every building that is not a block of houses.
int house_of(float alpha) {
	return clamp(int(round((1.0 - alpha) * 255.0 / 8.0)), 0, 31);
}
