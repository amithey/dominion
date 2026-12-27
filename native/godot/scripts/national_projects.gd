extends RefCounted
## What each nation really builds (native/LATE-GAME-2026-12-27.md, "National projects").
##
## A list for each of the 31 nations: programmes that country has under way, has decided on or argues about. A nation can
## build what is on its own list and nothing else, so Ethiopia plans dams and an airport and not a spaceport.
##
## [kind, name, billions of dollars, checked, words, lender, share lent, interest over the whole loan]
##   kind      the building (great_works.gd WORKS)
##   billions  what the real one costs, as far as it is known. The game's price is its fifth root (`price`), and what the
##             project gives grows and shrinks with that price (`scale`)
##   checked   1: the figure was read in a source on 2026-12-27; 0: general knowledge or an estimate
##   lender    a nation of the game by its id (it is repaid if it is in the match), or a bank by name. None: government
##             bonds (BONDS), or nobody at all where no market would lend (NO_CREDIT)

const COST_BASE := 5200.0
const COST_POWER := 0.2
const COST_LEAST := 3000.0
const COST_MOST := 15000.0
const BONDS := ["Government bonds", 0.4, 0.25]
const NO_CREDIT := ["north_korea", "houthis", "syria", "afghanistan", "sudan", "south_sudan", "yemen", "iran"]

const OF := {
	"usa": [
		["workShield", "Golden Dome", 185.0, 1, "Sensors and interceptors on land, at sea and in orbit. The government says $185 billion; the budget office of Congress counted far more."],
		["workRail", "California High-Speed Rail", 126.0, 0, "Los Angeles to San Francisco. Voters were promised it for 33 billion in 2008."],
		["workIndustry", "Stargate AI Campuses", 500.0, 0, "Data centres and chip plants, paid mostly by private companies.", "Technology companies", 0.6, 0.3],
		["workSpaceport", "Artemis Launch Complex", 93.0, 0, "Cape Canaveral, for the return to the Moon."],
		["workWater", "Delta Conveyance", 20.0, 0, "A tunnel that carries northern California's water south."],
		["workNuclear", "New AP1000 Fleet", 80.0, 0, "Ten large reactors begun by 2030 is the aim, after two in Georgia that cost twice their budget."]],
	"china": [
		["workDam", "Medog Hydropower Station", 167.0, 1, "The largest dam project on Earth, in the great bend of the Yarlung Tsangpo. Work began in July 2025, and India watches the river."],
		["workRail", "CR450 Network", 50.0, 0, "Trains at 400 km/h on the longest high-speed network of any country."],
		["workWater", "South-North Water Transfer", 80.0, 0, "Canals that bring the Yangtze's water to the dry north."],
		["workCapital", "Xiong'an New Area", 90.0, 0, "A new city that takes offices and universities out of Beijing."],
		["workFusion", "BEST Tokamak", 3.0, 0, "The burning-plasma machine at Hefei."],
		["workIndustry", "Big Fund Chip Plants", 47.0, 0, "The state's third chip fund, against foreign export bans."],
		["workSpaceport", "Wenchang Launch Site", 4.0, 0, "Pads on Hainan for the Moon rocket and the satellite networks."]],
	"germany": [
		["workRail", "Stuttgart 21 and the Main Lines", 72.0, 1, "The railway's great repair, out of the 500-billion special fund. The new station in Stuttgart is years late."],
		["workEnergy", "Hydrogen Core Network", 21.0, 0, "9,000 km of pipes for hydrogen, most of them old gas lines."],
		["workSolar", "North Sea Wind and SuedLink", 40.0, 0, "Wind from the coast, and a buried power line of 700 km to the factories of the south."],
		["workIndustry", "Dresden Chip Plant", 10.8, 0, "Silicon Saxony's new plant, half of it paid by the state."],
		["workFusion", "Wendelstein Power Plant", 7.0, 0, "The stellarator at Greifswald, grown into a power plant."],
		["workShield", "European Sky Shield", 12.0, 0, "Arrow, Patriot and IRIS-T bought together with more than twenty countries."]],
	"iran": [
		["workNuclear", "Hormoz Nuclear Plant", 25.0, 1, "Four reactors at Sirik, agreed with Russia in 2025.", "russia", 0.6, 0.2],
		["workWater", "Gulf of Oman Water Transfer", 0.3, 1, "Desalinated sea water pumped 800 km to thirsty Isfahan."],
		["workRail", "Rasht-Astara Railway", 1.7, 1, "The missing 160 km between Russia and the Gulf, built together with Russia.", "russia", 0.8, 0.15],
		["workCapital", "Makran Capital", 80.0, 0, "Tehran sinks and runs dry, so the government talks of a new capital by the sea."],
		["workSpaceport", "Chabahar Space Centre", 1.0, 0, "A launch site by the ocean, close to the equator."],
		["workEnergy", "South Pars Pressure Programme", 17.0, 0, "Compressors that keep the world's largest gas field flowing."]],
	"russia": [
		["workRail", "Moscow-St Petersburg High-Speed Line", 29.0, 1, "679 km in a little over two hours. 2.35 trillion roubles."],
		["workEnergy", "Power of Siberia 2", 30.0, 0, "A pipeline that would send Europe's lost gas to China through Mongolia.", "china", 0.4, 0.25],
		["workSpaceport", "Vostochny Cosmodrome", 7.5, 0, "Russia's own way to orbit, in the Far East. Several of its builders went to prison."],
		["workPort", "Northern Sea Route Ports", 24.0, 0, "Arctic harbours and nuclear icebreakers."],
		["workNuclear", "Proryv Fast Reactor", 2.0, 0, "A reactor at Seversk that burns what others leave behind."],
		["workShield", "S-500 Moscow Shield", 10.0, 0, "New interceptors round the capital."]],
	"india": [
		["workRail", "Mumbai-Ahmedabad Bullet Train", 13.0, 1, "508 km of Japanese high-speed railway, on a Japanese loan.", "japan", 0.8, 0.05],
		["workPort", "Vadhavan Port", 9.1, 1, "A deep harbour on made land north of Mumbai, meant to be one of the world's ten largest."],
		["workWater", "Ken-Betwa River Link", 5.3, 0, "The first link of the plan to join India's rivers."],
		["workDam", "Siang Dam", 13.0, 0, "11,000 MW in Arunachal, an answer to China's dam upstream."],
		["workSpaceport", "Kulasekarapattinam Spaceport", 0.12, 1, "A second launch site, for small satellites: cheap, as India's space programme is."],
		["workShield", "Sudarshan Chakra", 15.0, 0, "The shield over cities and temples promised on Independence Day 2025."],
		["workIndustry", "Dholera Chip Plant", 11.0, 0, "India's first large chip plant. The state pays half."]],
	"japan": [
		["workRail", "Chuo Shinkansen", 72.0, 1, "The magnetic train from Tokyo to Nagoya, most of it in tunnels. Eleven trillion yen, and not before 2035."],
		["workIndustry", "Rapidus Chip Plant", 32.0, 1, "Two-nanometre chips from Hokkaido, half paid by the state."],
		["workFusion", "JT-60 Power Plant", 6.0, 0, "The great tokamak at Naka, and the plant that should follow it."],
		["workSpaceport", "Tanegashima Space Centre", 2.0, 0, "Home of the H3 rocket."],
		["workNuclear", "Reactor Restarts", 20.0, 0, "Sea walls and new safety works for the reactors that stopped after Fukushima."],
		["workShield", "Aegis Defence Ships", 8.0, 0, "Two large ships that carry the missile shield, and the network behind them."]],
	"turkiye": [
		["workNuclear", "Akkuyu Nuclear Plant", 25.0, 1, "Four Russian reactors by the Mediterranean, a tenth of the country's power. Russia builds it, pays for it and will own it.", "russia", 0.85, 0.25],
		["workPort", "Canal Istanbul", 15.0, 0, "A second Bosphorus, 45 km long. Istanbul's own mayor fought it."],
		["workFarm", "Southeastern Anatolia Project", 32.0, 0, "22 dams and the canals behind them on the Euphrates and Tigris. The neighbours downstream count the water."],
		["workShield", "Steel Dome", 6.5, 0, "Home-made radars, missiles and guns joined in one network."],
		["workEnergy", "Sakarya Gas Field", 10.0, 0, "Gas from the bottom of the Black Sea."],
		["workHomes", "Earthquake Homes", 50.0, 0, "Hundreds of thousands of homes after the earthquakes of 2023."]],
	"israel": [
		["workRail", "Tel Aviv Metro", 48.0, 1, "Three lines, 150 km and more than a hundred stations. 177 billion shekels, the largest project the country has known."],
		["workShield", "Iron Beam and Arrow 4", 5.0, 0, "Lasers and new interceptors above Iron Dome and David's Sling."],
		["workWater", "Sorek Desalination Works", 0.8, 0, "Most of the country's drinking water comes from the sea."],
		["workEnergy", "Leviathan Expansion", 2.4, 0, "More gas from the deep field, much of it for Egypt."],
		["workIndustry", "Kiryat Gat Chip Plant", 25.0, 0, "The largest investment a company ever promised in Israel, begun and stopped and argued over.", "Technology companies", 0.6, 0.3],
		["workSpaceport", "Palmachim Launch Site", 0.5, 0, "Rockets that fly west, against the turning Earth, so as not to cross the neighbours."]],
	"uk": [
		["workRail", "High Speed 2", 120.0, 1, "London to Birmingham. The northern half was cancelled, and the rest still grows dearer.", "", 0.0, 0.0, 0.9],
		["workNuclear", "Sizewell C", 51.0, 0, "Two large reactors in Suffolk. The state is the first owner.", "National Wealth Fund", 0.6, 0.3],
		["workFusion", "STEP Fusion", 13.0, 0, "A round tokamak on the ground of an old coal plant, to give power in the 2040s."],
		["workSolar", "Dogger Bank Wind Farm", 14.0, 0, "The largest wind farm at sea.", "Energy companies", 0.6, 0.3],
		["workAirport", "Heathrow Third Runway", 28.0, 0, "Argued over since 1968.", "Airport owners", 0.7, 0.3],
		["workSpaceport", "SaxaVord Spaceport", 0.05, 0, "Small rockets from the northern tip of Shetland."]],
	"south_korea": [
		["workIndustry", "Yongin Chip Cluster", 650.0, 1, "The largest group of chip plants in the world, paid by two companies. The state brings the water and the power.", "Samsung and SK", 0.7, 0.3],
		["workRail", "Great Train Express", 30.0, 0, "Deep fast lines that bring Seoul's far suburbs within half an hour."],
		["workCapital", "Sejong City", 20.0, 0, "The ministries moved south; the parliament is to follow."],
		["workAirport", "Gadeokdo Airport", 10.0, 0, "An airport for Busan on an island, half of it on made land."],
		["workFusion", "K-DEMO", 9.0, 0, "The power plant after the KSTAR tokamak."],
		["workShield", "Korean Air and Missile Defence", 8.0, 0, "L-SAM and Cheongung, with Seoul 50 km from the border."],
		["workSpaceport", "Naro Space Centre", 1.6, 0, "Home of the Nuri rocket."]],
	"saudi": [
		["workCapital", "Diriyah and NEOM", 63.0, 1, "The Line, a city 170 km long, was halted in 2026. Diriyah, by the capital, goes on."],
		["workEnergy", "Jafurah Gas Field", 100.0, 0, "Shale gas for the power stations, so that more oil can be sold."],
		["workWater", "Ras Al-Khair Works", 7.2, 0, "No country makes more fresh water out of the sea."],
		["workSolar", "NEOM Green Hydrogen", 8.4, 0, "Sun and wind turned into ammonia for export.", "International banks", 0.7, 0.3],
		["workRail", "Saudi Landbridge", 7.0, 0, "950 km from the Red Sea to the Gulf.", "china", 0.4, 0.2],
		["workAirport", "King Salman Airport", 30.0, 0, "Six runways for Riyadh."]],
	"brazil": [
		["workRoad", "Santos-Guaruja Tunnel", 1.3, 1, "The first undersea road tunnel of the country, below its largest port. Planned for a hundred years."],
		["workRail", "Transnordestina Railway", 3.0, 0, "1,200 km from the dry inland to the sea, begun in 2006."],
		["workNuclear", "Angra 3", 9.0, 1, "Begun in 1984, two thirds built, and it stands still. Finishing and giving up cost about the same.", "", 0.0, 0.0, 0.9],
		["workWater", "Sao Francisco River Transfer", 2.6, 0, "Two canals that bring a river to twelve million people in the dry north-east."],
		["workEnergy", "Buzios Pre-Salt Field", 40.0, 0, "Oil from under two kilometres of water and as much salt.", "china", 0.3, 0.2],
		["workSpaceport", "Alcantara Launch Centre", 0.4, 0, "Two degrees from the equator, the best place on Earth to launch from. An explosion stopped it in 2003."]],
	"indonesia": [
		["workPort", "Giant Sea Wall", 100.0, 1, "575 km along the coast of Java, where the cities sink. Fifteen to twenty years of work."],
		["workCapital", "Nusantara", 32.0, 0, "A new capital in the forest of Borneo, because Jakarta sinks."],
		["workRail", "Whoosh to Surabaya", 7.3, 0, "The first high-speed line in South-East Asia, on Chinese loans that are hard to repay.", "china", 0.75, 0.3],
		["workFarm", "Merauke Food Estate", 8.0, 0, "Rice and sugar on two million hectares of Papua. The people of the forest protest."],
		["workMine", "Morowali Nickel Park", 15.0, 0, "Half the world's nickel, smelted at home by law.", "china", 0.6, 0.25],
		["workSolar", "Java Sun and Storage", 12.0, 0, "Panels on reservoirs, and batteries for the islands.", "Asian Development Bank", 0.6, 0.12]],
	"ukraine": [
		["workHomes", "Reconstruction of Homes", 90.0, 1, "Of the 588 billion the war's damage will take, homes need about 90.", "Ukraine donor platform", 0.7, 0.05],
		["workRail", "European Gauge Railway", 5.0, 0, "Tracks 85 mm narrower, so that trains go through to the Union. The first line opened in 2025.", "European Investment Bank", 0.7, 0.1],
		["workDam", "Kakhovka Dam", 1.5, 0, "Blown up in June 2023. A lake of 18 cubic kilometres ran into the sea.", "World Bank", 0.6, 0.1],
		["workNuclear", "Khmelnytskyi 3 and 4", 5.0, 0, "Two reactors left half built, with parts bought in Bulgaria."],
		["workShield", "European Air Shield", 10.0, 0, "Patriots, SAMP/T and thousands of interceptor drones.", "Ukraine donor platform", 0.7, 0.05],
		["workMine", "Critical Minerals Fund", 3.0, 0, "Lithium, titanium and graphite, dug together with the United States.", "usa", 0.5, 0.2]],
	"north_korea": [
		["workHomes", "Pyongyang 50,000 Homes", 3.0, 0, "Ten thousand flats a year in the capital, done by soldiers. The mining towns are next."],
		["workIndustry", "20x10 Regional Factories", 2.0, 0, "Factories in twenty counties a year, for ten years."],
		["workFarm", "Sepho and Ongjin Tideland", 1.0, 0, "Fields won from the hills and from the sea."],
		["workDam", "Tanchon Power Station", 1.5, 0, "A tunnel of 60 km through the mountains, dug by hand by youth brigades."],
		["workPort", "Wonsan-Kalma Resort", 1.0, 0, "A beach for twenty thousand guests, opened in 2025 after ten years."],
		["workSpaceport", "Sohae Launching Station", 0.6, 0, "Rockets for satellites, which the neighbours call missiles."]],
	"egypt": [
		["workCapital", "New Administrative Capital", 58.0, 0, "Ministries, a tower of 394 metres and room for six million in the desert east of Cairo.", "china", 0.3, 0.2],
		["workNuclear", "El Dabaa Nuclear Plant", 30.0, 1, "Four Russian reactors by the sea, 4,800 MW. Russia lends 25 of the 30 billion, for 22 years.", "russia", 0.83, 0.2],
		["workRail", "Green Line High-Speed Railway", 9.0, 1, "2,000 km that join the Red Sea, the Mediterranean and the Nile.", "Export banks", 0.7, 0.2],
		["workFarm", "New Delta Project", 5.0, 0, "Two million acres of desert, watered through the largest treatment plant in the world."],
		["workEnergy", "Zohr Gas Field", 12.0, 0, "The largest gas field in the Mediterranean, and falling already."],
		["workSolar", "Benban Solar Park", 4.0, 0, "Six million panels near Aswan.", "World Bank", 0.7, 0.1]],
	"australia": [
		["workDam", "Snowy 2.0", 14.5, 1, "Water pumped up a mountain when the wind blows. It was promised for 2 billion Australian dollars and costs 22.", "", 0.0, 0.0, 0.9],
		["workRail", "Inland Rail", 29.0, 1, "Melbourne to Brisbane without the coast. In 2026 the northern part was shelved."],
		["workAirport", "Western Sydney Airport", 4.0, 0, "A second airport after seventy years of talk."],
		["workSolar", "Australia-Asia PowerLink", 24.0, 0, "Sun from the Northern Territory, by cable to Singapore."],
		["workMine", "Critical Minerals Strategy", 3.0, 0, "Lithium and rare earths refined at home, so that not only China can.", "usa", 0.4, 0.15],
		["workPort", "Henderson Submarine Yard", 8.0, 0, "Docks in the west for the nuclear submarines."],
		["workSpaceport", "Bowen Spaceport", 0.1, 0, "A private pad in Queensland."]],
	"pakistan": [
		["workRail", "Main Line 1", 10.0, 1, "Karachi to Peshawar, 1,700 km. China hesitated for years; the Asian bank begins with the south.", "Asian Development Bank", 0.7, 0.15],
		["workDam", "Diamer-Bhasha Dam", 14.0, 1, "272 metres high on the Indus, 4,500 MW. People gave to it by text message."],
		["workNuclear", "Chashma 5", 3.7, 0, "A Chinese reactor of 1,200 MW.", "china", 0.8, 0.15],
		["workPort", "Gwadar Port", 1.6, 0, "The sea end of China's corridor, guarded by a division.", "china", 0.8, 0.2],
		["workMine", "Reko Diq Copper Mine", 7.0, 0, "Copper and gold in Balochistan for forty years.", "saudi", 0.4, 0.2],
		["workFarm", "Green Pakistan Canals", 3.3, 0, "Six canals into the desert. Sindh stopped the roads until they were put on hold."]],
	"iraq": [
		["workRoad", "Development Road", 17.0, 1, "1,200 km of motorway and railway from the Gulf to Turkiye.", "turkiye", 0.3, 0.2],
		["workPort", "Grand Faw Port", 7.0, 0, "The longest breakwater in the world, at the only sea the country has."],
		["workWater", "Common Seawater Supply", 5.7, 1, "Five million barrels of sea water a day for the oil fields, so that the rivers can go to the people."],
		["workEnergy", "Gas Growth Project", 10.0, 0, "Gas that was burned at the wells for a century, brought to power stations.", "france", 0.6, 0.2],
		["workHomes", "Bismayah New City", 10.0, 0, "A hundred thousand homes by Baghdad.", "south_korea", 0.5, 0.2],
		["workSolar", "Basra Solar Plants", 1.5, 0, "Panels in the hottest province, where the power fails every summer."]],
	"syria": [
		["workHomes", "Rebuilding the Cities", 75.0, 1, "The World Bank counts 216 billion for the whole country. 75 of them are homes."],
		["workEnergy", "Gas Plants with Qatar", 7.0, 1, "Four gas plants and a solar one, half of the power the country needs.", "Qatari and Turkish companies", 0.7, 0.2],
		["workPort", "Tartus Port", 0.8, 1, "Thirty years for a harbour company from Dubai.", "DP World", 0.8, 0.2],
		["workAirport", "Damascus Airport", 4.0, 0, "Struck again and again in the war, and to be made new for 31 million travellers.", "Qatari companies", 0.7, 0.2],
		["workRail", "Hejaz Railway", 1.0, 0, "The old line to Turkiye and Jordan.", "turkiye", 0.6, 0.1],
		["workFarm", "Euphrates Irrigation", 2.0, 0, "The canals of the north-east, after drought and war."]],
	"afghanistan": [
		["workFarm", "Qosh Tepa Canal", 0.68, 1, "285 km dug from the Amu Darya to water half a million hectares, with the state's own money. The neighbours lose the water."],
		["workEnergy", "TAPI Gas Pipeline", 10.0, 1, "Gas from Turkmenistan to Pakistan and India, planned since the nineties.", "Turkmenistan", 0.8, 0.15],
		["workRail", "Trans-Afghan Railway", 7.0, 1, "From Uzbekistan through the Hindu Kush to the sea.", "Uzbek railways", 0.6, 0.15],
		["workMine", "Mes Aynak Copper Mine", 3.0, 0, "One of the largest deposits of copper, below a Buddhist city.", "china", 0.8, 0.2],
		["workDam", "Kunar Dam", 1.0, 0, "Power for the east. Pakistan drinks from the same river."],
		["workHomes", "New Kabul", 5.0, 0, "A second Kabul for people who came back by the million."]],
	"yemen": [
		["workWater", "Aden Desalination", 0.08, 1, "The first of its kind in the city, given by Saudi Arabia.", "saudi", 0.8, 0.0],
		["workPort", "Aden Container Port", 0.5, 0, "Once the second busiest harbour of the world."],
		["workEnergy", "Balhaf Gas Terminal", 4.5, 0, "It stands since 2015. To open it again would pay for the state.", "france", 0.5, 0.2],
		["workHomes", "Rebuilding Programme", 5.0, 0, "Homes, schools and hospitals, after ten years of war.", "saudi", 0.7, 0.05],
		["workRoad", "Aden-Taiz Road", 0.6, 0, "The front line cut the main road, and lorries crawl over the mountains.", "World Bank", 0.7, 0.05],
		["workSolar", "Shabwa and Aden Solar", 0.3, 0, "Panels, where fuel for the power stations never comes on time."]],
	"houthis": [
		["workPort", "Hodeidah and Ras Isa", 1.4, 1, "Seven tenths of the north's food comes through it. Air strikes broke the cranes."],
		["workAirport", "Sanaa Airport", 0.5, 1, "Every aircraft it had was destroyed on the ground in 2025."],
		["workFarm", "Tihama Fields", 0.3, 0, "Grain on the coastal plain, against the blockade."],
		["workSolar", "Rooftop Sun", 0.5, 0, "Panels on every roof: the war made a country without a grid one of the most solar on Earth."],
		["workWater", "Sanaa Water Basin", 0.6, 0, "The wells go deeper every year. The capital may be the first in the world to run dry."],
		["workHomes", "Homes in Saada", 0.8, 0, "The north rebuilt after years of bombing."]],
	"ethiopia": [
		["workDam", "Grand Renaissance Dam", 5.0, 1, "The largest dam in Africa: 5,150 MW on the Blue Nile, fourteen years of work, paid by the people with bonds. Egypt fears for its water.", "The people's bonds", 0.3, 0.1],
		["workAirport", "Bishoftu Airport", 12.5, 1, "The largest airport of Africa, for its largest airline. Begun in January 2026.", "African Development Bank", 0.7, 0.2],
		["workRail", "Addis Ababa-Djibouti Railway", 4.5, 0, "The way to the sea of a country without one.", "china", 0.7, 0.25],
		["workFarm", "National Wheat Programme", 2.0, 0, "Winter wheat under irrigation, so that a hungry country can export.", "African Development Bank", 0.4, 0.05],
		["workEnergy", "Ogaden Gas and Fertiliser", 2.5, 0, "A fertiliser plant next to the gas wells, built with Nigeria's richest company.", "nigeria", 0.6, 0.2],
		["workHomes", "Addis Ababa Corridors", 3.0, 0, "New streets and flats through the old quarters. Many who lived there had to go."]],
	"nigeria": [
		["workRoad", "Lagos-Calabar Coastal Road", 12.5, 0, "750 km of concrete along the sea.", "Deutsche Bank and others", 0.6, 0.3],
		["workDam", "Mambilla Dam", 5.8, 0, "3,050 MW, planned since 1972 and never begun. The courts were busier than the builders.", "china", 0.8, 0.2],
		["workEnergy", "Trans-Sahara Gas and AKK Line", 13.0, 0, "Gas from the Delta to the north, and one day to Europe."],
		["workRail", "Lagos-Kano Railway", 8.3, 0, "The old colonial line on a modern gauge.", "china", 0.7, 0.25],
		["workPort", "Lekki Deep Sea Port", 1.5, 0, "The first harbour of the country that takes the largest ships.", "china", 0.6, 0.2],
		["workCapital", "Eko Atlantic", 6.0, 0, "A city on land taken back from the sea at Lagos.", "Private investors", 0.7, 0.3]],
	"sudan": [
		["workFarm", "Gezira Scheme", 2.0, 0, "The largest irrigated farm in the world under one management, broken by the war."],
		["workHomes", "Khartoum Rebuilt", 15.0, 0, "The capital was fought over for two years, house by house.", "saudi", 0.4, 0.05],
		["workWater", "Port Sudan Waterworks", 0.055, 1, "Water for a city that became the capital overnight.", "saudi", 0.7, 0.0],
		["workAirport", "Khartoum Airport", 1.0, 0, "The war began on its runway."],
		["workPort", "Port Sudan", 1.5, 0, "The country's one door to the sea. Russia asks for a naval berth in it.", "saudi", 0.4, 0.1],
		["workMine", "Red Sea and Desert Gold", 1.0, 0, "The gold that pays for both sides of the war."]],
	"south_sudan": [
		["workRoad", "Roads for Gold", 2.0, 1, "1,031 km of paved road in a country that has a few hundred, paid with a gold mine.", "Contractor paid in gold", 0.7, 0.25],
		["workEnergy", "Pipeline to Djibouti", 3.5, 0, "All its oil leaves through Sudan's war. Another way out has been planned since independence."],
		["workDam", "Fula Rapids Dam", 1.4, 0, "890 MW on the White Nile. The country has almost no grid."],
		["workWater", "Dykes of the Sudd", 0.3, 0, "Walls against floods that did not go down for five years.", "World Bank", 0.6, 0.0],
		["workHomes", "Homes for the Returned", 0.8, 0, "For a million people who came back from another war.", "World Bank", 0.6, 0.0],
		["workFarm", "Aweil Rice Scheme", 0.2, 0, "Rich soil that feeds nobody yet.", "African Development Bank", 0.6, 0.05]],
	"france": [
		["workNuclear", "Six EPR2 Reactors", 100.0, 1, "The first at Penly, for 2038. The state lends three fifths of it.", "State savings bank", 0.6, 0.15],
		["workRail", "Grand Paris Express", 42.0, 0, "200 km of metro round Paris."],
		["workFusion", "ITER", 25.0, 0, "35 countries build one machine at Cadarache.", "The other members", 0.55, 0.0],
		["workSpaceport", "Guiana Space Centre", 4.0, 0, "Europe's port to orbit, by the equator.", "European Space Agency", 0.4, 0.0],
		["workIndustry", "National AI Campus", 11.0, 0, "Computing on nuclear power, part of 109 billion promised by investors in 2025.", "Private investors", 0.7, 0.3],
		["workShield", "SAMP/T New Generation", 5.0, 0, "Aster interceptors, made with Italy."],
		["workPort", "Seine-Nord Canal", 6.0, 0, "107 km that let the barges of the Rhine reach Paris.", "European Union", 0.4, 0.0]],
	"italy": [
		["workRoad", "Messina Strait Bridge", 15.7, 1, "The longest span in the world, 3,300 metres, to Sicily. The Court of Auditors stopped it in 2025."],
		["workRail", "Turin-Lyon Base Tunnel", 13.0, 0, "57 km under the Alps.", "European Union", 0.45, 0.0],
		["workWater", "MOSE Barrier", 7.0, 0, "78 gates that rise from the sea floor and keep Venice dry. It came years late, after a corruption trial."],
		["workFusion", "DTT Tokamak", 0.7, 0, "The machine at Frascati that studies how to carry the heat away.", "European Investment Bank", 0.4, 0.1],
		["workShield", "Michelangelo Dome", 6.0, 0, "Radars and interceptors in one net, announced in 2025."],
		["workSolar", "Southern Sun Parks", 9.0, 0, "Panels in Sicily and Apulia, and a cable under the sea to bring it north.", "European Investment Bank", 0.5, 0.1]],
	"netherlands": [
		["workWater", "Delta Works", 28.0, 0, "Dams and storm gates that keep a quarter of the country above water, raised again as the sea rises."],
		["workNuclear", "Zeeland Reactors", 30.0, 0, "Two new plants, at Terneuzen."],
		["workIndustry", "Project Beethoven", 2.7, 0, "Homes, roads and power for Eindhoven, so that the maker of chip machines stays."],
		["workSolar", "North Sea Wind", 25.0, 0, "21,000 MW at sea.", "Energy companies", 0.6, 0.3],
		["workPort", "Maasvlakte", 4.0, 0, "Rotterdam grows into the sea on its own sand.", "Port of Rotterdam", 0.6, 0.15],
		["workRail", "Lelylijn", 14.0, 0, "A fast line to the north that every government promises.", "European Union", 0.3, 0.0]],
}

## The nation's own projects by kind: {key: {name, cost, real, words, lender, lent, interest, over}}.
static func plans(id: String) -> Dictionary:
	if _made.has(id): return _made[id]
	var out := {}
	for row in OF.get(id, []):
		var plan := {"name": row[1], "real": float(row[2]), "cost": price(float(row[2])), "words": row[4]}
		if row.size() > 6 and float(row[6]) > 0.0: plan.merge({"lender": row[5], "lent": float(row[6]), "interest": float(row[7])})
		elif not id in NO_CREDIT: plan.merge({"lender": BONDS[0], "lent": BONDS[1], "interest": BONDS[2]})
		if row.size() > 8: plan.over = float(row[8])
		out[row[0]] = plan
	_made[id] = out
	return out
static var _made := {}

static func price(billions: float) -> float:
	return roundf(clampf(COST_BASE * pow(billions, COST_POWER), COST_LEAST, COST_MOST) / 100.0) * 100.0

## A lender by name: a nation's id reads as its name, a bank as it is written.
static func lender_words(who: String) -> String:
	return str({"usa": "the United States", "uk": "Britain", "saudi": "Saudi Arabia", "south_korea": "South Korea"}.get(who, who.capitalize() if OF.has(who) else who))
