# National projects: every nation its own (2026-12-27)

Asked for by Amit: deep research on every country, so that each has national projects that fit it (Ethiopia would not build a space
station), and so that they become part of managing the budget. Which projects, which kinds, every price, effect, loan and rule below is
Claude's choice. This replaces the six works every nation shared (LATE-GAME-2026-12-27.md); stages, audits, extensions and fairs are as
written there.

## What the research says

- **A country builds what its land, its money and its fears ask for.** Dams where there is a river and no grid (Ethiopia, Pakistan, China),
  desalination where there is a coast and no river (Israel, Saudi Arabia, Yemen), sea walls where the ground sinks (Indonesia, the
  Netherlands), homes where there was a war or an earthquake (Ukraine, Syria, Turkiye), a shield where missiles fall.
- **The poor build on borrowed money, and the lender is part of the story.** Russia lends Egypt $25 of the $30 billion of El Dabaa for 22
  years and pays for all of Akkuyu itself; Japan lends for India's bullet train; China for railways and ports from Djibouti to Gwadar;
  the African Development Bank leads the 70% of Bishoftu that is debt. Afghanistan digs Qosh Tepa with its own money, because nobody lends.
- **Prices change while they are built.** Snowy 2.0 went from 12 to 22 billion Australian dollars in this last review alone. HS2 lost its northern half
  and now costs 88 to 103 billion pounds. The Line was halted in 2026, Messina's bridge by the Court of Auditors, Inland Rail north of Parkes shelved.

## Rules (scripts/national_projects.gd, scripts/great_works.gd)

- 31 lists, 191 projects, six or seven for each nation, no two alike. A nation can build only what is on its list. Rivals too: what stands first on
  the list is what they are really set on, their policy at home decides the rest.
- Seventeen kinds of building. New ones, each with its own Blender model (tools/models/blender/build_national_projects.py): dam, nuclear station, gas
  terminal, sun and wind park, port (on the coast only), airport, industry campus, irrigation, bridge and motorway, housing, mine.
- **Price**: $5,200 times the fifth root of the real cost in billions, between $3,000 and $15,000. What a project gives follows its price,
  between half and one and a quarter of what its kind gives. So the poor country's small project is cheap and does less.
- **The investment line**: 0, 10, 20 or 35% of the income goes to a fund that pays the stages before the treasury does. It stays until it is
  changed. It is in the National Works window (N) and on the Budget page of the world level. The fund can be taken back.
- **Loans**: the real lender where one is known, else government bonds (40%, a quarter interest), and no credit where no market would lend.
  The lender pays its share of every stage. From the day the work stands it is paid back over ten minutes. A lender that is a nation of
  the match gets the money, and thanks (+6) at the end; it does not lend to a country it fights or hates (below -40). An instalment that
  cannot be paid becomes state debt. You may choose to pay for it all yourself.
- **Running costs**: 0.004% of the promised price a second for what stands, half as much again for each extension. With an empty treasury the works stand idle.
- What is owed on a work does not count toward an economic victory.

## The lists

Real cost: a figure read in a source on 2026-12-27; "(est.)" is general knowledge or an estimate, not checked that day.

| Nation | Project | Kind | Real cost, $bn | Price | Lender |
|---|---|---|---|---|---|
| usa | Golden Dome | National Air Shield | 185 | $14,800 | bonds, 40% |
|  | California High-Speed Rail | High-Speed Railway | 126 (est.) | $13,700 | bonds, 40% |
|  | Stargate AI Campuses | National Industry Campus | 500 (est.) | $15,000 | Technology companies, 60% |
|  | Artemis Launch Complex | National Spaceport | 93 (est.) | $12,900 | bonds, 40% |
|  | Delta Conveyance | National Water Scheme | 20 (est.) | $9,500 | bonds, 40% |
|  | New AP1000 Fleet | Nuclear Power Station | 80 (est.) | $12,500 | bonds, 40% |
| china | Medog Hydropower Station | Great Dam | 167 | $14,500 | bonds, 40% |
|  | CR450 Network | High-Speed Railway | 50 (est.) | $11,400 | bonds, 40% |
|  | South-North Water Transfer | National Water Scheme | 80 (est.) | $12,500 | bonds, 40% |
|  | Xiong'an New Area | New Capital District | 90 (est.) | $12,800 | bonds, 40% |
|  | BEST Tokamak | Fusion Power Plant | 3 (est.) | $6,500 | bonds, 40% |
|  | Big Fund Chip Plants | National Industry Campus | 47 (est.) | $11,200 | bonds, 40% |
|  | Wenchang Launch Site | National Spaceport | 4 (est.) | $6,900 | bonds, 40% |
| germany | Stuttgart 21 and the Main Lines | High-Speed Railway | 72 | $12,200 | bonds, 40% |
|  | Hydrogen Core Network | Gas and Pipeline Programme | 21 (est.) | $9,600 | bonds, 40% |
|  | North Sea Wind and SuedLink | Great Sun and Wind Park | 40 (est.) | $10,900 | bonds, 40% |
|  | Dresden Chip Plant | National Industry Campus | 10.8 (est.) | $8,400 | bonds, 40% |
|  | Wendelstein Power Plant | Fusion Power Plant | 7 (est.) | $7,700 | bonds, 40% |
|  | European Sky Shield | National Air Shield | 12 (est.) | $8,500 | bonds, 40% |
| iran | Hormoz Nuclear Plant | Nuclear Power Station | 25 | $9,900 | russia, 60% |
|  | Gulf of Oman Water Transfer | National Water Scheme | 0.3 | $4,100 |  |
|  | Rasht-Astara Railway | High-Speed Railway | 1.7 | $5,800 | russia, 80% |
|  | Makran Capital | New Capital District | 80 (est.) | $12,500 |  |
|  | Chabahar Space Centre | National Spaceport | 1 (est.) | $5,200 |  |
|  | South Pars Pressure Programme | Gas and Pipeline Programme | 17 (est.) | $9,200 |  |
| russia | Moscow-St Petersburg High-Speed Line | High-Speed Railway | 29 | $10,200 | bonds, 40% |
|  | Power of Siberia 2 | Gas and Pipeline Programme | 30 (est.) | $10,300 | china, 40% |
|  | Vostochny Cosmodrome | National Spaceport | 7.5 (est.) | $7,800 | bonds, 40% |
|  | Northern Sea Route Ports | Deep-Sea Port | 24 (est.) | $9,800 | bonds, 40% |
|  | Proryv Fast Reactor | Nuclear Power Station | 2 (est.) | $6,000 | bonds, 40% |
|  | S-500 Moscow Shield | National Air Shield | 10 (est.) | $8,200 | bonds, 40% |
| india | Mumbai-Ahmedabad Bullet Train | High-Speed Railway | 13 | $8,700 | japan, 80% |
|  | Vadhavan Port | Deep-Sea Port | 9.1 | $8,100 | bonds, 40% |
|  | Ken-Betwa River Link | National Water Scheme | 5.3 (est.) | $7,300 | bonds, 40% |
|  | Siang Dam | Great Dam | 13 (est.) | $8,700 | bonds, 40% |
|  | Kulasekarapattinam Spaceport | National Spaceport | 0.12 | $3,400 | bonds, 40% |
|  | Sudarshan Chakra | National Air Shield | 15 (est.) | $8,900 | bonds, 40% |
|  | Dholera Chip Plant | National Industry Campus | 11 (est.) | $8,400 | bonds, 40% |
| japan | Chuo Shinkansen | High-Speed Railway | 72 | $12,200 | bonds, 40% |
|  | Rapidus Chip Plant | National Industry Campus | 32 | $10,400 | bonds, 40% |
|  | JT-60 Power Plant | Fusion Power Plant | 6 (est.) | $7,400 | bonds, 40% |
|  | Tanegashima Space Centre | National Spaceport | 2 (est.) | $6,000 | bonds, 40% |
|  | Reactor Restarts | Nuclear Power Station | 20 (est.) | $9,500 | bonds, 40% |
|  | Aegis Defence Ships | National Air Shield | 8 (est.) | $7,900 | bonds, 40% |
| turkiye | Akkuyu Nuclear Plant | Nuclear Power Station | 25 | $9,900 | russia, 85% |
|  | Canal Istanbul | Deep-Sea Port | 15 (est.) | $8,900 | bonds, 40% |
|  | Southeastern Anatolia Project | Great Irrigation Scheme | 32 (est.) | $10,400 | bonds, 40% |
|  | Steel Dome | National Air Shield | 6.5 (est.) | $7,600 | bonds, 40% |
|  | Sakarya Gas Field | Gas and Pipeline Programme | 10 (est.) | $8,200 | bonds, 40% |
|  | Earthquake Homes | National Housing Programme | 50 (est.) | $11,400 | bonds, 40% |
| israel | Tel Aviv Metro | High-Speed Railway | 48 | $11,300 | bonds, 40% |
|  | Iron Beam and Arrow 4 | National Air Shield | 5 (est.) | $7,200 | bonds, 40% |
|  | Sorek Desalination Works | National Water Scheme | 0.8 (est.) | $5,000 | bonds, 40% |
|  | Leviathan Expansion | Gas and Pipeline Programme | 2.4 (est.) | $6,200 | bonds, 40% |
|  | Kiryat Gat Chip Plant | National Industry Campus | 25 (est.) | $9,900 | Technology companies, 60% |
|  | Palmachim Launch Site | National Spaceport | 0.5 (est.) | $4,500 | bonds, 40% |
| uk | High Speed 2 | High-Speed Railway | 120 | $13,500 | bonds, 40% |
|  | Sizewell C | Nuclear Power Station | 51 (est.) | $11,400 | National Wealth Fund, 60% |
|  | STEP Fusion | Fusion Power Plant | 13 (est.) | $8,700 | bonds, 40% |
|  | Dogger Bank Wind Farm | Great Sun and Wind Park | 14 (est.) | $8,800 | Energy companies, 60% |
|  | Heathrow Third Runway | International Airport | 28 (est.) | $10,100 | Airport owners, 70% |
|  | SaxaVord Spaceport | National Spaceport | 0.05 (est.) | $3,000 | bonds, 40% |
| south korea | Yongin Chip Cluster | National Industry Campus | 650 | $15,000 | Samsung and SK, 70% |
|  | Great Train Express | High-Speed Railway | 30 (est.) | $10,300 | bonds, 40% |
|  | Sejong City | New Capital District | 20 (est.) | $9,500 | bonds, 40% |
|  | Gadeokdo Airport | International Airport | 10 (est.) | $8,200 | bonds, 40% |
|  | K-DEMO | Fusion Power Plant | 9 (est.) | $8,100 | bonds, 40% |
|  | Korean Air and Missile Defence | National Air Shield | 8 (est.) | $7,900 | bonds, 40% |
|  | Naro Space Centre | National Spaceport | 1.6 (est.) | $5,700 | bonds, 40% |
| saudi | Diriyah and NEOM | New Capital District | 63 | $11,900 | bonds, 40% |
|  | Jafurah Gas Field | Gas and Pipeline Programme | 100 (est.) | $13,100 | bonds, 40% |
|  | Ras Al-Khair Works | National Water Scheme | 7.2 (est.) | $7,700 | bonds, 40% |
|  | NEOM Green Hydrogen | Great Sun and Wind Park | 8.4 (est.) | $8,000 | International banks, 70% |
|  | Saudi Landbridge | High-Speed Railway | 7 (est.) | $7,700 | china, 40% |
|  | King Salman Airport | International Airport | 30 (est.) | $10,300 | bonds, 40% |
| brazil | Santos-Guaruja Tunnel | Great Bridge and Motorway | 1.3 | $5,500 | bonds, 40% |
|  | Transnordestina Railway | High-Speed Railway | 3 (est.) | $6,500 | bonds, 40% |
|  | Angra 3 | Nuclear Power Station | 9 | $8,100 | bonds, 40% |
|  | Sao Francisco River Transfer | National Water Scheme | 2.6 (est.) | $6,300 | bonds, 40% |
|  | Buzios Pre-Salt Field | Gas and Pipeline Programme | 40 (est.) | $10,900 | china, 30% |
|  | Alcantara Launch Centre | National Spaceport | 0.4 (est.) | $4,300 | bonds, 40% |
| indonesia | Giant Sea Wall | Deep-Sea Port | 100 | $13,100 | bonds, 40% |
|  | Nusantara | New Capital District | 32 (est.) | $10,400 | bonds, 40% |
|  | Whoosh to Surabaya | High-Speed Railway | 7.3 (est.) | $7,700 | china, 75% |
|  | Merauke Food Estate | Great Irrigation Scheme | 8 (est.) | $7,900 | bonds, 40% |
|  | Morowali Nickel Park | National Mining Project | 15 (est.) | $8,900 | china, 60% |
|  | Java Sun and Storage | Great Sun and Wind Park | 12 (est.) | $8,500 | Asian Development Bank, 60% |
| ukraine | Reconstruction of Homes | National Housing Programme | 90 | $12,800 | Ukraine donor platform, 70% |
|  | European Gauge Railway | High-Speed Railway | 5 (est.) | $7,200 | European Investment Bank, 70% |
|  | Kakhovka Dam | Great Dam | 1.5 (est.) | $5,600 | World Bank, 60% |
|  | Khmelnytskyi 3 and 4 | Nuclear Power Station | 5 (est.) | $7,200 | bonds, 40% |
|  | European Air Shield | National Air Shield | 10 (est.) | $8,200 | Ukraine donor platform, 70% |
|  | Critical Minerals Fund | National Mining Project | 3 (est.) | $6,500 | usa, 50% |
| north korea | Pyongyang 50,000 Homes | National Housing Programme | 3 (est.) | $6,500 |  |
|  | 20x10 Regional Factories | National Industry Campus | 2 (est.) | $6,000 |  |
|  | Sepho and Ongjin Tideland | Great Irrigation Scheme | 1 (est.) | $5,200 |  |
|  | Tanchon Power Station | Great Dam | 1.5 (est.) | $5,600 |  |
|  | Wonsan-Kalma Resort | Deep-Sea Port | 1 (est.) | $5,200 |  |
|  | Sohae Launching Station | National Spaceport | 0.6 (est.) | $4,700 |  |
| egypt | New Administrative Capital | New Capital District | 58 (est.) | $11,700 | china, 30% |
|  | El Dabaa Nuclear Plant | Nuclear Power Station | 30 | $10,300 | russia, 83% |
|  | Green Line High-Speed Railway | High-Speed Railway | 9 | $8,100 | Export banks, 70% |
|  | New Delta Project | Great Irrigation Scheme | 5 (est.) | $7,200 | bonds, 40% |
|  | Zohr Gas Field | Gas and Pipeline Programme | 12 (est.) | $8,500 | bonds, 40% |
|  | Benban Solar Park | Great Sun and Wind Park | 4 (est.) | $6,900 | World Bank, 70% |
| australia | Snowy 2.0 | Great Dam | 14.5 | $8,900 | bonds, 40% |
|  | Inland Rail | High-Speed Railway | 29 | $10,200 | bonds, 40% |
|  | Western Sydney Airport | International Airport | 4 (est.) | $6,900 | bonds, 40% |
|  | Australia-Asia PowerLink | Great Sun and Wind Park | 24 (est.) | $9,800 | bonds, 40% |
|  | Critical Minerals Strategy | National Mining Project | 3 (est.) | $6,500 | usa, 40% |
|  | Henderson Submarine Yard | Deep-Sea Port | 8 (est.) | $7,900 | bonds, 40% |
|  | Bowen Spaceport | National Spaceport | 0.1 (est.) | $3,300 | bonds, 40% |
| pakistan | Main Line 1 | High-Speed Railway | 10 | $8,200 | Asian Development Bank, 70% |
|  | Diamer-Bhasha Dam | Great Dam | 14 | $8,800 | bonds, 40% |
|  | Chashma 5 | Nuclear Power Station | 3.7 (est.) | $6,800 | china, 80% |
|  | Gwadar Port | Deep-Sea Port | 1.6 (est.) | $5,700 | china, 80% |
|  | Reko Diq Copper Mine | National Mining Project | 7 (est.) | $7,700 | saudi, 40% |
|  | Green Pakistan Canals | Great Irrigation Scheme | 3.3 (est.) | $6,600 | bonds, 40% |
| iraq | Development Road | Great Bridge and Motorway | 17 | $9,200 | turkiye, 30% |
|  | Grand Faw Port | Deep-Sea Port | 7 (est.) | $7,700 | bonds, 40% |
|  | Common Seawater Supply | National Water Scheme | 5.7 | $7,400 | bonds, 40% |
|  | Gas Growth Project | Gas and Pipeline Programme | 10 (est.) | $8,200 | france, 60% |
|  | Bismayah New City | National Housing Programme | 10 (est.) | $8,200 | south_korea, 50% |
|  | Basra Solar Plants | Great Sun and Wind Park | 1.5 (est.) | $5,600 | bonds, 40% |
| syria | Rebuilding the Cities | National Housing Programme | 75 | $12,300 |  |
|  | Gas Plants with Qatar | Gas and Pipeline Programme | 7 | $7,700 | Qatari and Turkish companies, 70% |
|  | Tartus Port | Deep-Sea Port | 0.8 | $5,000 | DP World, 80% |
|  | Damascus Airport | International Airport | 4 (est.) | $6,900 | Qatari companies, 70% |
|  | Hejaz Railway | High-Speed Railway | 1 (est.) | $5,200 | turkiye, 60% |
|  | Euphrates Irrigation | Great Irrigation Scheme | 2 (est.) | $6,000 |  |
| afghanistan | Qosh Tepa Canal | Great Irrigation Scheme | 0.68 | $4,800 |  |
|  | TAPI Gas Pipeline | Gas and Pipeline Programme | 10 | $8,200 | Turkmenistan, 80% |
|  | Trans-Afghan Railway | High-Speed Railway | 7 | $7,700 | Uzbek railways, 60% |
|  | Mes Aynak Copper Mine | National Mining Project | 3 (est.) | $6,500 | china, 80% |
|  | Kunar Dam | Great Dam | 1 (est.) | $5,200 |  |
|  | New Kabul | National Housing Programme | 5 (est.) | $7,200 |  |
| yemen | Aden Desalination | National Water Scheme | 0.08 | $3,100 | saudi, 80% |
|  | Aden Container Port | Deep-Sea Port | 0.5 (est.) | $4,500 |  |
|  | Balhaf Gas Terminal | Gas and Pipeline Programme | 4.5 (est.) | $7,000 | france, 50% |
|  | Rebuilding Programme | National Housing Programme | 5 (est.) | $7,200 | saudi, 70% |
|  | Aden-Taiz Road | Great Bridge and Motorway | 0.6 (est.) | $4,700 | World Bank, 70% |
|  | Shabwa and Aden Solar | Great Sun and Wind Park | 0.3 (est.) | $4,100 |  |
| houthis | Hodeidah and Ras Isa | Deep-Sea Port | 1.4 | $5,600 |  |
|  | Sanaa Airport | International Airport | 0.5 | $4,500 |  |
|  | Tihama Fields | Great Irrigation Scheme | 0.3 (est.) | $4,100 |  |
|  | Rooftop Sun | Great Sun and Wind Park | 0.5 (est.) | $4,500 |  |
|  | Sanaa Water Basin | National Water Scheme | 0.6 (est.) | $4,700 |  |
|  | Homes in Saada | National Housing Programme | 0.8 (est.) | $5,000 |  |
| ethiopia | Grand Renaissance Dam | Great Dam | 5 | $7,200 | The people's bonds, 30% |
|  | Bishoftu Airport | International Airport | 12.5 | $8,600 | African Development Bank, 70% |
|  | Addis Ababa-Djibouti Railway | High-Speed Railway | 4.5 (est.) | $7,000 | china, 70% |
|  | National Wheat Programme | Great Irrigation Scheme | 2 (est.) | $6,000 | African Development Bank, 40% |
|  | Ogaden Gas and Fertiliser | Gas and Pipeline Programme | 2.5 (est.) | $6,200 | nigeria, 60% |
|  | Addis Ababa Corridors | National Housing Programme | 3 (est.) | $6,500 | bonds, 40% |
| nigeria | Lagos-Calabar Coastal Road | Great Bridge and Motorway | 12.5 (est.) | $8,600 | Deutsche Bank and others, 60% |
|  | Mambilla Dam | Great Dam | 5.8 (est.) | $7,400 | china, 80% |
|  | Trans-Sahara Gas and AKK Line | Gas and Pipeline Programme | 13 (est.) | $8,700 | bonds, 40% |
|  | Lagos-Kano Railway | High-Speed Railway | 8.3 (est.) | $7,900 | china, 70% |
|  | Lekki Deep Sea Port | Deep-Sea Port | 1.5 (est.) | $5,600 | china, 60% |
|  | Eko Atlantic | New Capital District | 6 (est.) | $7,400 | Private investors, 70% |
| sudan | Gezira Scheme | Great Irrigation Scheme | 2 (est.) | $6,000 |  |
|  | Khartoum Rebuilt | National Housing Programme | 15 (est.) | $8,900 | saudi, 40% |
|  | Port Sudan Waterworks | National Water Scheme | 0.055 | $3,000 | saudi, 70% |
|  | Khartoum Airport | International Airport | 1 (est.) | $5,200 |  |
|  | Port Sudan | Deep-Sea Port | 1.5 (est.) | $5,600 | saudi, 40% |
|  | Red Sea and Desert Gold | National Mining Project | 1 (est.) | $5,200 |  |
| south sudan | Roads for Gold | Great Bridge and Motorway | 2 | $6,000 | Contractor paid in gold, 70% |
|  | Pipeline to Djibouti | Gas and Pipeline Programme | 3.5 (est.) | $6,700 |  |
|  | Fula Rapids Dam | Great Dam | 1.4 (est.) | $5,600 |  |
|  | Dykes of the Sudd | National Water Scheme | 0.3 (est.) | $4,100 | World Bank, 60% |
|  | Homes for the Returned | National Housing Programme | 0.8 (est.) | $5,000 | World Bank, 60% |
|  | Aweil Rice Scheme | Great Irrigation Scheme | 0.2 (est.) | $3,800 | African Development Bank, 60% |
| france | Six EPR2 Reactors | Nuclear Power Station | 100 | $13,100 | State savings bank, 60% |
|  | Grand Paris Express | High-Speed Railway | 42 (est.) | $11,000 | bonds, 40% |
|  | ITER | Fusion Power Plant | 25 (est.) | $9,900 | The other members, 55% |
|  | Guiana Space Centre | National Spaceport | 4 (est.) | $6,900 | European Space Agency, 40% |
|  | National AI Campus | National Industry Campus | 11 (est.) | $8,400 | Private investors, 70% |
|  | SAMP/T New Generation | National Air Shield | 5 (est.) | $7,200 | bonds, 40% |
|  | Seine-Nord Canal | Deep-Sea Port | 6 (est.) | $7,400 | European Union, 40% |
| italy | Messina Strait Bridge | Great Bridge and Motorway | 15.7 | $9,000 | bonds, 40% |
|  | Turin-Lyon Base Tunnel | High-Speed Railway | 13 (est.) | $8,700 | European Union, 45% |
|  | MOSE Barrier | National Water Scheme | 7 (est.) | $7,700 | bonds, 40% |
|  | DTT Tokamak | Fusion Power Plant | 0.7 (est.) | $4,800 | European Investment Bank, 40% |
|  | Michelangelo Dome | National Air Shield | 6 (est.) | $7,400 | bonds, 40% |
|  | Southern Sun Parks | Great Sun and Wind Park | 9 (est.) | $8,100 | European Investment Bank, 50% |
| netherlands | Delta Works | National Water Scheme | 28 (est.) | $10,100 | bonds, 40% |
|  | Zeeland Reactors | Nuclear Power Station | 30 (est.) | $10,300 | bonds, 40% |
|  | Project Beethoven | National Industry Campus | 2.7 (est.) | $6,300 | bonds, 40% |
|  | North Sea Wind | Great Sun and Wind Park | 25 (est.) | $9,900 | Energy companies, 60% |
|  | Maasvlakte | Deep-Sea Port | 4 (est.) | $6,900 | Port of Rotterdam, 60% |
|  | Lelylijn | High-Speed Railway | 14 (est.) | $8,800 | European Union, 30% |

## Read on 2026-12-27

- Africa: engineeringnews.co.za (Bishoftu), [Ahram](https://english.ahram.org.eg/News/583367) and zawya.com and world-nuclear.org (El Dabaa), radiotamazuj.org
  (South Sudan's roads), riotimesonline.com (Mambilla), aljazeera.com (Gezira), Wikipedia (Koysha).
- Middle East: globes.co.il (Tel Aviv metro), agsi.org (Syria), shafaq.com (Development Road), guest.meed.com (seawater supply), newarab.com and semafor.com
  (Diriyah, The Line), stimson.org (Iran's water), [Dawn](https://www.dawn.com/news/1944798) (Hormoz), api.report.az (Rasht-Astara),
  [Arab News](https://www.arabnews.pk/node/2653037) (Aden), longwarjournal.org (Sanaa airport), cyprus-mail.com (Akkuyu).
- Asia and the Pacific: Al Jazeera (Medog; Korea's chips), 38north.org (North Korea), propakistani.pk (ML-1), timesca.com (Qosh Tepa), oilprice.com (TAPI),
  investindia.gov.in (Vadhavan), investortrust.id (sea wall), railjournal.com (maglev), miragenews.com (Snowy), Wikipedia (Inland Rail, Diamer-Bhasha).
- Europe and the Americas: nao.org.uk (HS2), ans.org (EPR2), en.ilsole24ore.com (Messina), cleanenergywire.org (Germany's fund), dutchnews.nl (reactors),
  trade.gov (Ukraine), terrabrasilnoticias.com (Santos-Guaruja), the CBO report above (Golden Dome).

## Measured

Three whole automatic matches (map small, normal, the bot as the United States against China, Germany and Iran), no script errors:

- Every rival built from its own list: Germany its main lines, North Sea wind, hydrogen network, Dresden chips, Wendelstein and Sky Shield; China
  CR450, Medog, the water transfer and Xiong'an; Iran the Hormoz plant, Rasht-Astara and Chabahar. The first stood at 30 to 35 minutes, one or two in weak years, four to
  six at the end. Their treasuries stayed at $100 to 4,000, with up to 8,000 set aside until the industrial era opens the works.
- The bot won one (diplomacy, 46 min) and lost two to Germany's technology at 57 and 58 min. Before this change rivals won by technology at 57 to 58 min too.
- The bot still held $20,000 to 33,000 at the end: it keeps half of the reserve on purpose, never uses the investment line, and in one match never reached the industrial era.
  The player's side has therefore been checked by rule, not played by a person.

## Tools

- `godot --headless --path . --script res://tools/late-game-check.gd` (94 checks, some of them that all 31 lists fit and can be built).
- `tools/late-game-views.gd -- nation 24` pictures one nation's window (24: Ethiopia); `-- works workDam ...` the models.
