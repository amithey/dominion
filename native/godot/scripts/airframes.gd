extends RefCounted
## Every aircraft and helicopter by its real type: how far it goes, how fast, how long it stays up, how hard it turns, what it
## carries, how it takes fuel and where it can land. Public figures (manufacturers, air forces, reference works), rounded;
## sources, doubts and the figures that are estimates: native/AIRCRAFT-2026-12-26.md.
##
## The game's own numbers come from these through real_scale.gd, the one rule from real kilometres to the game's metres, so an
## aircraft that reaches farther in life reaches farther here. Nothing here is a missile's: what a missile does once it has left
## the rail is not this file's business.

const Scale := preload("res://scripts/real_scale.gd")

## Columns of a row:
##   0 radius     combat radius without refuelling, km (support aircraft: how far out they work)
##   1 hours      endurance, h
##   2 cruise     km/h
##   3 top        km/h
##   4 payload    t (a helicopter's or a lifter's too)
##   5 air        air-to-air missiles carried
##   6 ground     guided anti-tank missiles or heavy stores; 0 = worked out from the payload
##   7 turn       best (instantaneous) turn rate, degrees a second
##   8 run        take-off run, m
##   9 traits     words:
##        boom / probe     takes fuel in the air by that system (neither: it cannot)
##        ab               an afterburner
##        gun              a cannon left when the missiles are gone
##        rough            works from short, unpaved or damaged strips (a forward base)
##        stovl            lands vertically: forward bases, any flat deck
##        cat              strengthened for catapult and arrester wire
##        ski              takes off over a ski-jump and is stopped by the wire
##        stealth          its load is inside the body
##        est              a programme or a secret: the figures are estimates
const TYPES := {
	# ---------------------------------------------------------------- fighters and strike fighters
	"f_15ex": [1272, 3.0, 917, 2655, 13.4, 12, 0, 21, 460, "boom ab gun"],
	"f_15i": [1270, 3.0, 917, 2655, 10.4, 8, 0, 20, 460, "boom ab gun"],
	"f_15sa": [1270, 3.0, 917, 2655, 13.4, 12, 0, 21, 460, "boom ab gun"],
	"f_15j": [1000, 2.8, 917, 2655, 7.3, 8, 0, 22, 300, "boom ab gun"],
	"f_16": [546, 2.2, 930, 2178, 7.7, 6, 0, 26, 450, "boom ab gun"],
	"kf_21": [1000, 2.6, 950, 2200, 7.7, 10, 0, 23, 460, "boom ab gun"],
	"f_35a": [1093, 2.6, 950, 1960, 8.2, 4, 0, 20, 550, "boom ab gun stealth"],
	"f_35i": [1093, 2.6, 950, 1960, 8.2, 4, 0, 20, 550, "boom ab gun stealth"],
	"f_35b": [833, 2.0, 950, 1960, 6.8, 4, 0, 18, 170, "probe ab stealth stovl"],
	"f_22": [850, 2.2, 1000, 2414, 1.0, 8, 2, 28, 480, "boom ab gun stealth"],
	"f_a_18": [720, 2.3, 1000, 1908, 8.05, 10, 0, 22, 430, "probe ab gun cat ski"],
	"f_7": [600, 1.5, 900, 2120, 2.0, 4, 0, 17, 700, "ab gun"],
	"gripen": [1500, 3.0, 950, 2130, 7.2, 9, 0, 25, 500, "probe ab gun rough"],
	"j_10c": [550, 2.2, 950, 1910, 5.6, 6, 0, 24, 400, "probe ab gun"],
	"j_16": [1500, 3.5, 950, 2120, 12.0, 12, 0, 21, 550, "probe ab gun"],
	"mig_29": [700, 1.8, 950, 2400, 4.0, 6, 0, 24, 250, "ab gun rough"],
	"rafale": [1850, 3.0, 950, 1912, 9.5, 8, 0, 25, 400, "probe ab gun"],
	"su_25_mig_29se": [700, 1.8, 950, 2400, 4.0, 6, 0, 24, 250, "ab gun rough"],
	"su_30k": [1500, 3.5, 950, 2120, 8.0, 10, 0, 22, 550, "probe ab gun"],
	"su_30mki": [1500, 3.75, 950, 2120, 8.13, 12, 0, 23, 550, "probe ab gun"],
	"su_35": [1600, 3.4, 1000, 2400, 8.0, 12, 0, 26, 450, "probe ab gun"],
	"su_34": [1100, 4.0, 900, 1900, 12.0, 4, 0, 15, 1100, "probe ab gun"],
	"typhoon": [1389, 2.8, 980, 2495, 9.0, 8, 0, 25, 300, "probe ab gun"],
	"eurofighter": [1389, 2.8, 980, 2495, 9.0, 8, 0, 25, 300, "probe ab gun"],
	"jf_17": [900, 2.4, 900, 1910, 4.6, 6, 0, 20, 600, "probe ab gun"],
	"f_5": [900, 1.8, 900, 1700, 3.2, 4, 0, 18, 610, "ab gun rough"],
	"fa_50": [444, 1.8, 900, 1837, 4.5, 4, 0, 21, 345, "ab gun"],
	"t_50iq": [444, 1.8, 900, 1837, 4.5, 4, 0, 21, 345, "ab gun"],
	"mirage_2000d": [780, 2.3, 950, 2000, 6.3, 2, 0, 22, 700, "probe ab"],
	"mirage_2000": [800, 2.3, 950, 2336, 6.3, 6, 0, 24, 500, "probe ab gun"],
	"tejas": [500, 2.0, 900, 1960, 4.0, 5, 0, 20, 460, "probe ab gun"],
	# fifth generation
	"j_20": [2000, 3.5, 1000, 2100, 11.0, 6, 0, 21, 500, "probe ab stealth est"],
	"su_57": [1250, 3.3, 1000, 2135, 7.5, 6, 0, 26, 400, "probe ab gun stealth"],
	"amca": [1000, 2.8, 950, 2200, 6.5, 4, 0, 22, 500, "probe ab gun stealth est"],
	"kaan": [1100, 2.8, 950, 2200, 7.0, 8, 0, 22, 500, "boom probe ab gun stealth est"],
	# programmes
	"f_47": [1850, 4.0, 1050, 2450, 8.0, 8, 0, 22, 600, "boom ab stealth est"],
	"j_36": [3000, 5.0, 1000, 2200, 12.0, 8, 0, 16, 800, "probe ab stealth est"],
	"gcap": [2000, 4.0, 1000, 2200, 9.0, 8, 0, 20, 600, "probe ab stealth est"],
	"fcas": [1700, 3.8, 1000, 2200, 9.0, 8, 0, 21, 550, "probe ab stealth est cat"],
	"scaf": [1700, 3.8, 1000, 2200, 9.0, 8, 0, 21, 550, "probe ab stealth est cat"],
	"fq_42": [1300, 4.0, 900, 1150, 1.0, 2, 0, 18, 600, "stealth est"],
	"mq_28": [1500, 5.0, 850, 1080, 0.5, 2, 0, 16, 600, "est"],
	"fh_97a": [1000, 6.0, 900, 1180, 1.0, 8, 0, 16, 600, "stealth est"],
	# ---------------------------------------------------------------- ground attack
	"a_10c": [463, 3.0, 560, 706, 7.26, 2, 0, 18, 945, "boom gun rough"],
	"su_25": [375, 2.0, 750, 950, 4.4, 2, 0, 16, 600, "gun rough"],
	"su_24": [615, 2.5, 900, 1654, 8.0, 2, 0, 11, 1300, "probe ab gun"],
	"tornado": [1390, 3.0, 850, 2400, 9.0, 2, 0, 13, 900, "probe ab gun"],
	"jaguar": [850, 2.5, 850, 1699, 4.5, 2, 0, 14, 880, "probe ab gun rough"],
	"mirage_5": [900, 2.0, 900, 2350, 4.0, 2, 0, 15, 1300, "ab gun"],
	"l_159": [565, 2.0, 700, 936, 2.34, 2, 0, 16, 440, "probe gun rough"],
	"a_29": [550, 3.4, 520, 590, 1.55, 2, 0, 20, 900, "gun rough"],
	# ---------------------------------------------------------------- bombers
	"b_52": [7210, 16.0, 844, 1047, 31.5, 0, 0, 5, 2900, "boom"],
	"b_21": [5000, 12.0, 900, 1010, 9.1, 0, 0, 7, 2000, "boom stealth est"],
	"h_6": [3500, 9.0, 768, 1050, 12.0, 0, 0, 5, 2500, ""],
	"tu_160": [7300, 15.0, 960, 2220, 45.0, 0, 0, 6, 2200, "probe ab"],
	# ---------------------------------------------------------------- unmanned
	"mq_9b": [2220, 34.0, 310, 390, 2.15, 2, 8, 10, 1100, ""],
	"mq_9": [925, 27.0, 313, 482, 1.7, 2, 8, 10, 900, ""],
	"bayraktar_tb2": [300, 27.0, 130, 222, 0.15, 0, 4, 14, 400, "rough"],
	"bayraktar_tb3": [1000, 24.0, 230, 296, 0.28, 0, 6, 14, 200, "rough ski cat"],
	"bayraktar_akinci": [2000, 24.0, 276, 361, 1.5, 2, 8, 9, 700, ""],
	"akinci": [2000, 24.0, 276, 361, 1.5, 2, 8, 9, 700, ""],
	"ch_4": [1000, 30.0, 180, 235, 0.35, 0, 4, 11, 500, ""],
	"heron_tp": [1000, 30.0, 330, 407, 2.7, 0, 8, 9, 800, ""],
	"heron": [350, 40.0, 130, 207, 0.25, 0, 0, 11, 500, ""],
	"hermes_900": [1000, 30.0, 112, 220, 0.35, 0, 4, 11, 500, ""],
	"kus_fs": [500, 24.0, 300, 360, 1.0, 0, 4, 10, 800, ""],
	"mohajer_6": [200, 12.0, 130, 200, 0.15, 0, 4, 12, 400, "rough"],
	"orion": [250, 24.0, 150, 200, 0.25, 0, 4, 12, 400, ""],
	"saetbyol": [500, 20.0, 250, 400, 1.0, 0, 6, 10, 900, "est"],
	"shaheen": [40, 1.0, 100, 150, 0.03, 0, 2, 20, 50, "rough est"],
	"shahpar": [1050, 14.0, 150, 222, 0.18, 0, 4, 12, 450, "rough"],
	"wing_loong_ii": [1500, 32.0, 230, 370, 0.48, 0, 12, 10, 700, ""],
	"wing_loong_i": [1000, 20.0, 180, 280, 0.2, 0, 4, 11, 500, ""],
	"taliban": [40, 1.0, 90, 130, 0.02, 0, 1, 18, 60, "rough est"],
	"shahed_129": [1000, 24.0, 150, 190, 0.4, 0, 8, 11, 500, "rough ski cat"],
	# ---------------------------------------------------------------- a carrier's own
	"j_15": [1200, 3.0, 950, 2100, 6.5, 10, 0, 21, 200, "probe ab gun cat ski"],
	"mig_29k": [850, 2.2, 950, 2200, 4.5, 8, 0, 23, 195, "probe ab gun ski cat"],
	"su_33": [1500, 3.4, 950, 2300, 6.5, 12, 0, 21, 195, "probe ab gun ski cat"],
	"af_1": [700, 2.0, 800, 1080, 3.7, 4, 0, 17, 370, "probe gun cat ski"],
	# ---------------------------------------------------------------- transport helicopters (payload: what they lift)
	"uh_60": [295, 2.3, 282, 294, 4.1, 0, 0, 40, 0, ""],
	"t70": [295, 2.3, 282, 294, 4.1, 0, 0, 40, 0, ""],
	"z_20": [280, 2.3, 280, 300, 4.0, 0, 0, 40, 0, ""],
	"mi_8": [240, 2.5, 230, 250, 4.0, 0, 8, 30, 0, ""],
	"mi_17": [250, 2.6, 230, 250, 4.0, 0, 8, 30, 0, ""],
	"nh90": [400, 4.0, 260, 300, 4.0, 0, 0, 38, 0, ""],
	"merlin": [460, 5.0, 278, 309, 5.4, 0, 0, 30, 0, ""],
	"h225m": [430, 4.3, 262, 324, 5.7, 0, 0, 32, 0, ""],
	"bell_412": [330, 3.7, 226, 259, 2.1, 0, 0, 36, 0, ""],
	"dhruv": [315, 3.7, 245, 291, 1.5, 0, 0, 40, 0, ""],
	"kuh_1": [225, 2.5, 260, 272, 3.7, 0, 0, 36, 0, ""],
	"shabaviz": [230, 2.4, 205, 220, 1.8, 0, 0, 34, 0, ""],
	# heavy lift
	"ch_47": [370, 2.6, 291, 302, 10.9, 0, 0, 28, 0, ""],
	"chinook": [370, 2.6, 291, 302, 10.9, 0, 0, 28, 0, ""],
	"ch_53k": [390, 3.5, 261, 315, 16.3, 0, 0, 24, 0, "probe"],
	"mi_26": [400, 3.0, 255, 295, 20.0, 0, 0, 20, 0, ""],
	"z_8": [410, 4.0, 248, 336, 5.0, 0, 0, 26, 0, ""],
	# ---------------------------------------------------------------- attack helicopters (ground: anti-tank missiles)
	"ah_64": [240, 2.5, 265, 293, 2.7, 2, 16, 50, 0, "gun"],
	"ka_52": [235, 2.0, 270, 315, 2.0, 4, 12, 50, 0, "gun"],
	"mi_28": [225, 2.0, 265, 300, 2.3, 2, 16, 42, 0, "gun"],
	"mi_24": [225, 2.2, 280, 335, 2.4, 0, 4, 28, 0, "gun"],
	"mi_35": [230, 2.2, 260, 310, 2.4, 0, 8, 30, 0, "gun"],
	"ah_2": [230, 2.2, 260, 310, 2.4, 0, 8, 30, 0, "gun"],
	"tiger": [400, 3.4, 230, 290, 1.8, 2, 8, 52, 0, "gun"],
	"t129": [270, 3.0, 269, 281, 1.2, 4, 8, 50, 0, "gun"],
	"aw129": [255, 3.0, 229, 278, 1.2, 2, 8, 50, 0, "gun"],
	"z_10": [300, 3.0, 230, 270, 1.5, 4, 8, 46, 0, "gun"],
	"lch": [275, 3.2, 260, 268, 1.75, 4, 8, 48, 0, "gun"],
	"ah_1": [255, 2.6, 227, 277, 1.0, 0, 8, 42, 0, "gun"],
	"toufan": [250, 2.6, 227, 277, 1.0, 0, 8, 42, 0, "gun"],
	# scouts
	"oh_1": [200, 2.5, 220, 278, 0.13, 4, 0, 48, 0, ""],
	"wildcat": [385, 2.7, 264, 291, 1.0, 0, 4, 44, 0, ""],
	# from ships
	"mh_60r": [410, 3.3, 270, 333, 4.1, 0, 4, 36, 0, ""],
	"s_70b": [370, 3.5, 270, 333, 4.1, 0, 4, 36, 0, ""],
	"sh_60": [400, 3.4, 260, 270, 4.0, 0, 4, 36, 0, ""],
	"sh_2g": [440, 5.0, 222, 256, 1.8, 0, 2, 34, 0, ""],
	"ka_27": [200, 4.0, 205, 270, 4.0, 0, 2, 32, 0, ""],
	"z_20f": [280, 2.8, 270, 300, 4.0, 0, 4, 36, 0, ""],
	"as565": [350, 4.0, 274, 306, 1.6, 0, 4, 42, 0, ""],
	# ---------------------------------------------------------------- eyes, ears and hunters
	"e_3": [1610, 11.0, 580, 855, 0.0, 0, 0, 5, 2000, "boom probe"],
	"e_767": [1850, 11.0, 720, 800, 0.0, 0, 0, 5, 2000, "boom"],
	"e_7": [1300, 10.0, 760, 853, 0.0, 0, 0, 6, 1800, "boom"],
	"a_50": [1000, 9.0, 750, 900, 0.0, 0, 0, 5, 1700, "probe"],
	"kj_500": [1200, 12.0, 470, 550, 0.0, 0, 0, 6, 1200, ""],
	"e_2c": [320, 6.0, 474, 648, 0.0, 0, 0, 8, 560, "cat"],
	"e_99": [800, 6.0, 750, 834, 0.0, 0, 0, 7, 1500, ""],
	"g550": [1900, 9.0, 830, 940, 0.0, 0, 0, 7, 1800, ""],
	"netra": [900, 5.0, 750, 834, 0.0, 0, 0, 7, 1500, "probe"],
	"saab_2000": [900, 9.0, 600, 665, 0.0, 0, 0, 8, 1300, ""],
	"g550_oron": [1900, 9.0, 830, 940, 0.0, 0, 0, 7, 1800, ""],
	"ea_18g": [720, 2.3, 1000, 1900, 8.05, 2, 0, 20, 430, "probe ab cat"],
	"j_16d": [1500, 3.5, 950, 2100, 8.0, 4, 0, 20, 550, "probe ab"],
	"p_8": [2222, 10.0, 815, 907, 9.0, 0, 5, 7, 2200, "boom"],
	"poseidon": [2222, 10.0, 815, 907, 9.0, 0, 5, 7, 2200, "boom"],
	"kawasaki_p_1": [2500, 10.0, 833, 996, 9.0, 0, 8, 8, 1700, ""],
	"il_38": [2200, 12.0, 600, 650, 5.0, 0, 6, 7, 1300, ""],
	"y_8": [2000, 10.0, 550, 660, 5.0, 0, 6, 7, 1300, ""],
	"p_3": [2490, 13.0, 610, 761, 9.0, 0, 8, 8, 1300, ""],
	"cn_235": [1300, 8.0, 450, 509, 1.5, 0, 2, 10, 600, "rough"],
	"p_72": [1100, 8.0, 460, 510, 1.5, 0, 2, 10, 1000, ""],
	"atlantique": [1850, 14.0, 555, 648, 3.5, 0, 8, 9, 1800, ""],
	# ---------------------------------------------------------------- tankers (payload: the fuel they can give away)
	"kc_46": [1850, 11.0, 850, 915, 94.0, 0, 0, 6, 2400, "boom boom_out drogue_out"],
	"kc_135": [1850, 11.0, 850, 933, 68.0, 0, 0, 6, 2700, "boom_out drogue_out"],
	"kc_767": [1850, 10.0, 850, 915, 72.0, 0, 0, 6, 2400, "boom_out drogue_out"],
	"a330_mrtt": [1850, 11.0, 860, 880, 65.0, 0, 0, 6, 2500, "boom_out drogue_out"],
	"voyager": [1850, 11.0, 860, 880, 65.0, 0, 0, 6, 2500, "drogue_out"],
	"kc_30": [1850, 11.0, 860, 880, 65.0, 0, 0, 6, 2500, "boom_out drogue_out"],
	"kc_330": [1850, 11.0, 860, 880, 65.0, 0, 0, 6, 2500, "boom_out drogue_out"],
	"il_78": [1800, 8.0, 750, 850, 60.0, 0, 0, 5, 1700, "drogue_out"],
	"yy_20": [1800, 9.0, 800, 900, 60.0, 0, 0, 5, 1700, "drogue_out"],
	"boeing_707": [1800, 9.0, 850, 970, 55.0, 0, 0, 6, 2700, "boom_out drogue_out"],
	"kc_130": [1000, 9.0, 540, 670, 26.0, 0, 0, 9, 950, "drogue_out rough"],
	"kc_390": [1300, 8.0, 850, 988, 23.0, 0, 0, 9, 1100, "drogue_out rough probe"],
}

## A type with no row of its own flies as the usual aircraft of its class.
const CLASS := {
	"jet": [600, 2.0, 900, 2000, 4.0, 4, 0, 20, 600, "ab gun"],
	"stealthFighter": [1000, 2.6, 950, 2000, 6.5, 4, 0, 20, 500, "probe ab gun stealth est"],
	"raptor": [850, 2.2, 1000, 2414, 1.0, 8, 2, 28, 480, "boom ab gun stealth"],
	"sixthGen": [1850, 4.0, 1000, 2200, 8.0, 8, 0, 20, 600, "probe ab stealth est"],
	"wingman": [1300, 4.0, 900, 1150, 1.0, 2, 0, 18, 600, "stealth est"],
	"lightFighter": [550, 2.0, 900, 1900, 4.5, 4, 0, 21, 450, "ab gun"],
	"jf17": [900, 2.4, 900, 1910, 4.6, 6, 0, 20, 600, "probe ab gun"],
	"attackJet": [500, 2.2, 750, 1000, 4.5, 2, 0, 16, 700, "gun rough"],
	"superTucano": [550, 3.4, 520, 590, 1.55, 2, 0, 20, 900, "gun rough"],
	"bomber": [3000, 9.0, 800, 1000, 12.0, 0, 0, 5, 2400, ""],
	"raider": [5000, 12.0, 900, 1010, 9.1, 0, 0, 7, 2000, "boom stealth est"],
	"drone": [250, 16.0, 150, 220, 0.2, 0, 4, 12, 450, "rough"],
	"akinci": [2000, 24.0, 276, 361, 1.5, 2, 8, 9, 700, ""],
	"helicopter": [250, 2.5, 240, 270, 3.5, 0, 0, 34, 0, ""],
	"gunship": [230, 2.3, 250, 290, 1.8, 0, 8, 42, 0, "gun"],
	"scoutHelicopter": [250, 2.6, 230, 270, 0.3, 0, 0, 44, 0, ""],
	"heavyLift": [370, 2.8, 260, 295, 10.0, 0, 0, 26, 0, ""],
	"navalHelicopter": [350, 3.4, 260, 300, 3.5, 0, 4, 36, 0, ""],
	"aewc": [1200, 9.0, 700, 830, 0.0, 0, 0, 6, 1700, ""],
	"ewJet": [900, 2.6, 900, 1900, 5.0, 2, 0, 18, 600, "probe ab"],
	"maritimePatrol": [1800, 10.0, 600, 750, 5.0, 0, 6, 8, 1400, ""],
	"tanker": [1500, 9.0, 800, 880, 50.0, 0, 0, 6, 2200, "drogue_out"],
	"carrierJet": [720, 2.3, 950, 1900, 6.5, 6, 0, 21, 300, "probe ab gun cat ski"],
	"carrierDrone": [600, 18.0, 180, 260, 0.3, 0, 4, 13, 200, "cat ski rough"],
}

## A type's name in the game that begins with something else than its row's key.
const ALIAS := {
	"bell_412epi": "bell_412", "mq_9a": "mq_9", "p_8a": "p_8", "raam": "f_15i", "ra_am": "f_15i", "su_25_mig": "su_25_mig_29se", "rq": "mq_9", "seaguardian": "mq_9b", "protector": "mq_9b",
	"nh90_sea": "nh90", "nh90_nfh": "nh90", "e_7a": "e_7", "e_7t": "e_7", "p_8i": "p_8", "p_3am": "p_3", "p_3c": "p_3", "p_72a": "p_72",
	"kf_21_boramae": "kf_21", "jas_39": "gripen", "jas_39e": "gripen", "jas_39c": "gripen", "mq_9b_seaguardian": "mq_9b", "f_15ex_eagle": "f_15ex", "f_16c": "f_16", "f_16iq": "f_16", "mi_8amtsh": "mi_8",
	"uh_60m": "uh_60", "uh_60ja": "uh_60", "ka_52m": "ka_52", "mi_24v": "mi_24", "mi_35p": "mi_35", "mi_28ne": "mi_28", "ah_64e": "ah_64",
	"ah_64d": "ah_64", "ah_64djp": "ah_64", "ah_1f": "ah_1", "e_3a": "e_3", "e_3f": "e_3", "e_3g": "e_3", "a_50u": "a_50", "il_38n": "il_38", "y_8q": "y_8",
	"b_52h": "b_52", "h_6k": "h_6", "tu_160m": "tu_160", "ch_4b": "ch_4", "su_35s": "su_35", "su_24mk": "su_24", "f_5e": "f_5", "f_5m": "f_5", "f_7ni": "f_7",
	"su_34ew": "su_34", "ka_27pl": "ka_27", "sh_60k": "sh_60", "z_8l": "z_8", "ch_47f": "ch_47", "ch_47d": "ch_47", "ch_47ja": "ch_47",
	"f_a_18e": "f_a_18", "f_a_18f": "f_a_18", "j_15t": "j_15", "kc_46a": "kc_46", "kc_135r": "kc_135", "kc_767a": "kc_767", "kc_767j": "kc_767",
	"kc_30a": "kc_30", "il_78m": "il_78", "il_78mki": "il_78", "il_78mp": "il_78", "yy_20a": "yy_20", "kc_130h": "kc_130", "kc_130b": "kc_130", "kc_130j": "kc_130",
}

const ROTARY := ["helicopter", "gunship", "scoutHelicopter", "heavyLift", "navalHelicopter"]

static var _cache := {}

static func slug(text: String) -> String:
	return preload("res://scripts/craft_models.gd").slug(text)

## The row for an aircraft called `name` of class `key`: {type, est, radius, hours, ...}. The longest beginning of the name that
## has a row wins ("F-16IQ Fighting Falcon" -> f_16).
static func of_name(key: String, name: String) -> Dictionary:
	var id := key + "|" + name
	if _cache.has(id):
		return _cache[id]
	var words := slug(name)
	var type := ""
	while words != "" and type == "":
		if TYPES.has(words):
			type = words
		elif ALIAS.has(words):
			type = ALIAS[words]
		else:
			var cut := words.rfind("_")
			words = "" if cut < 0 else words.left(cut)
	var row: Array = TYPES[type] if type != "" else CLASS.get(key, CLASS.jet)
	var traits: PackedStringArray = str(row[9]).split(" ", false)
	var out := {"type": type, "name": name, "radius_km": float(row[0]), "hours": float(row[1]), "cruise_kmh": float(row[2]), "top_kmh": float(row[3]),
		"payload_t": float(row[4]), "air": int(row[5]), "ground": int(row[6]), "turn": float(row[7]), "run_m": float(row[8]), "traits": traits,
		"rotary": key in ROTARY}
	_cache[id] = out
	return out

## The type `unit` really is: its nation's own (national_variants.gd), a carrier's aircraft by its navy.
static func of(world: Node, unit: Dictionary) -> Dictionary:
	var held = unit.get("airframe")
	if held != null:
		return held
	var spec := of_owner(world, int(unit.owner), str(unit.key))
	unit.airframe = spec
	return spec

static func of_owner(world: Node, owner: int, key: String) -> Dictionary:
	var name := ""
	if world != null and owner >= 0 and owner < world.map.nations.size():
		if key in ["carrierJet", "carrierDrone"]:
			name = str(load("res://scripts/war_tools.gd").WING_AIRCRAFT.get(str(world.map.nations[owner].get("id", "")), ""))
		else:
			name = load("res://scripts/national_variants.gd").name_for(world, owner, key)
			var up: Dictionary = load("res://scripts/unit_quality.gd").upgrade(world, owner, load("res://scripts/factions.gd").identity(world, owner), key)
			if not up.is_empty():
				name = str(up.name)
	return of_name(key, name)

static func has(spec: Dictionary, word: String) -> bool:
	return word in spec.traits

# ---------------------------------------------------------------- in the game's own measures

## How far out it can fight and still come home, in the game's metres.
static func radius(spec: Dictionary) -> float:
	return Scale.metres(spec.radius_km)

static func cruise(spec: Dictionary) -> float:
	return Scale.speed(float(spec.cruise_kmh) / 3.6)

## Its best speed in a dash (with the afterburner lit, if it has one).
static func top(spec: Dictionary) -> float:
	return maxf(Scale.speed(float(spec.top_kmh) / 3.6), cruise(spec) * 1.05)

## Seconds it can stay up: an hour is 100 s, two hours 146, a day 575 (time is pressed together more the longer it lasts, as
## distance is).
static func endurance(spec: Dictionary) -> float:
	return 100.0 * pow(float(spec.hours), 0.55)

## Turn rate at its best speed, radians a second. The game's clock runs about two and a half times faster than the sky's.
static func turn_rate(spec: Dictionary) -> float:
	return clampf(deg_to_rad(float(spec.turn)) * 2.4, 0.42, 1.9)

## Metres of runway it needs in the game (a runway is about 21 m).
static func take_off_run(spec: Dictionary) -> float:
	return clampf(Scale.metres(float(spec.run_m) / 1000.0), 4.5, 21.0)

## What it carries, in firing passes: against aircraft (two missiles a pass), and against the ground and ships (two guided
## missiles a pass, or about a tonne and a half of bombs; a bomber lays three and a half tonnes at a time).
static func load_of(key: String, spec: Dictionary) -> Dictionary:
	var air := ceili(float(spec.air) / 2.0)
	var ground := 0
	if int(spec.ground) > 0:
		ground = maxi(1, ceili(float(spec.ground) / 2.0))
	elif key in ["bomber", "raider"]:
		ground = clampi(roundi(float(spec.payload_t) / 3.5), 3, 9)
	elif key in ["aewc", "scoutHelicopter", "tanker"]:
		ground = 0
	elif key in ["helicopter", "heavyLift"]:
		ground = 6
	elif key in ["carrierJet", "carrierDrone"]:
		# Off a deck it goes up light: what it can bring back aboard, not all it can lift.
		return {"air": clampi(ceili(float(spec.air) / 4.0), 0, 2), "ground": clampi(roundi(float(spec.payload_t) / 2.5), 1, 3), "gun": 2 if has(spec, "gun") else 0}
	else:
		ground = clampi(roundi(float(spec.payload_t) / 1.6), 1, 7)
		if has(spec, "stealth"):
			ground = mini(ground, 4)   # only what the bays hold
	return {"air": air, "ground": ground, "gun": (14 if key == "gunship" else 6) if has(spec, "gun") else 0}

## One line of the real figures, for the unit's card.
static func card(spec: Dictionary) -> String:
	var bits := ["Combat radius %s" % Scale.text(spec.radius_km), "cruise %d km/h" % int(spec.cruise_kmh), "top %d km/h" % int(spec.top_kmh)]
	if float(spec.payload_t) >= 0.1:
		bits.append("payload %s t" % String.num(spec.payload_t, 1))
	return " · ".join(bits) + (" (estimates)" if has(spec, "est") else "")
