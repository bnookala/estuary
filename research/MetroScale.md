# How long should the city stay in the window?

At a ground speed of 250 m/s, flying 60 km takes four minutes. Flying 130 km takes eight minutes and forty seconds. Cruise uses those orders of magnitude for Sydney and Los Angeles respectively. The exact crossing time varies with heading, open water, terrain and the distance of the route from the core.

## Reference and measurement

The common reference is [Demographia World Urban Areas, 19th edition, 2023, Schedule 3](https://selfreliancecentral.com/wp-content/uploads/2023/10/db-worldua.pdf#page=43). The first two numeric columns describe built-up land and its population density. City limits, commuting zones and areas covered by roofs answer different questions. Even published urban-area boundaries vary. For example, the [US Census 2020 urban areas](https://cdn.www.census.gov/programs-surveys/geography/guidance/geo-areas/urban-rural/2020-ua-facts.html) separate San José from San Francisco–Oakland.

The last two numeric columns measure the synthetic development field, in a fixed orientation at the origin. Each city links to a NASA orbital view that informed the design. This transfers broad geography and spatial relationships into fictional regions. Node coordinates, bearings and shorelines are invented.

| Orbital reference | Built-up km² | People/km² | Synthetic potential km² | Synthetic span km, east × south | What to look for from the plane |
| --- | ---: | ---: | ---: | ---: | --- |
| [Chicago](https://science.nasa.gov/earth/earth-observatory/windy-city-of-lights-153622/) | 6,532 | 1,371 | 6,611 | 82 × 123 | A strong survey grid inland from a long lakefront. Employment spreads inland and along the lake. |
| [Los Angeles](https://science.nasa.gov/earth/earth-observatory/los-angeles-2343/) | 6,918 | 2,253 | 6,998 | 132 × 86 | Broad east–west basin with several job peaks and a long suburban reach past the core. |
| [San Francisco–San José](https://science.nasa.gov/earth/earth-observatory/san-francisco-region-at-night-82198/) | 3,634 | 1,883 | 3,668 | 64 × 106 | A peninsula and separate bands of development around a dark central bay. |
| [Seattle](https://science.nasa.gov/earth/earth-observatory/shaping-the-emerald-city/) | 3,131 | 1,278 | 3,290 | 56 × 117 | Two long channels pinch the central strip. Smaller centres continue far north and south. |
| [Tokyo–Yokohama](https://science.nasa.gov/earth/earth-observatory/tokyo-2854/) | 8,775 | 4,306 | 8,729 | 133 × 117 | A crescent of close employment centres feeds suburban branches around a recessed bay. |
| [Osaka–Kobe–Kyoto](https://science.nasa.gov/earth/earth-observatory/kansai-airport-4215/) | 3,020 | 4,939 | 2,959 | 84 × 61 | Several concentrated peaks stretch between a narrow bayside strip and inland nodes. |
| [Sydney](https://science.nasa.gov/earth/earth-observatory/sydney-australia-2539/) | 2,194 | 2,204 | 2,126 | 56 × 60 | An inlet cuts into the core. Irregular suburban branches extend west, with short coastal arms. |
| [Melbourne](https://science.nasa.gov/earth/earth-observatory/melbourne-australia-89585/) | 2,880 | 1,635 | 2,885 | 79 × 62 | The dominant central peak sits above a rounded bay. Secondary centres fan out to either side. |
| [New York](https://science.nasa.gov/earth/earth-observatory/new-york-city-83828/) | 11,344 | 1,886 | 11,557 | 140 × 131 | Two close vertical peaks, a long dividing channel, an outer harbour and many outer nodes. |

## Calibration and limits

A 500 m grid measures land where development potential reaches 0.20. Each accepted sample contributes 0.25 km². The input elevation comes from the synthetic coastal mask. This isolates the regional model from local slope, river carving, rights of way, runways, parcel decisions and rendering budgets. **The synthetic figures describe potential development before those local constraints.** Counting occupied blocks in rendered tiles is a separate measurement.

Five seeds (1847, 31, 712, 2026, 9013) set each profile's axis multiplier. After the first pass the adjustment was proportional to the square root of target area divided by measured mean area. For instance, Seattle needed more land after carving its water bodies. Three separate seeds (88007, 70277, 98837) produced the mean areas in the table. Their largest mean deviation from reference is about 5.1%. Spans average the maximum minus minimum accepted sample coordinates across all eight seeds. Water and rural gaps inside those bounds are common. Run `swift test -c release --filter MetroScaleTests` to reproduce the area check.

## Native model

[MetroScale.swift](../Native/EstuaryKit/MetroScale.swift) groups 5 × 5 streaming tiles into a 163.84 km square planning region. Coordinates are global metres east and south. A world seed and signed region coordinates determine a repeatable profile, rotation, displaced core, secondary centres and airport. Cruise can query any tile independently. All tiles in one region compute the same field. Beyond 76 km from the displaced core, both the development and coastal influences have faded away. There is a rural separation between regions. The current one-region, one-metro cadence limits the variety of intercity spacing.

The urban envelope starts with an area-equivalent radius. Aspect, offset, seeded irregularities and coastlines reshape it. Distinct levels of smooth noise warp headlands at 16 km, 5 km and 1.3 km scales. Development uses a separate set of 11 km, 3.6 km and 1.15 km scales to break up broad suburban districts. Population density adjusts the intensity of background development. Each secondary centre links to a preceding one. Job pressure peaks near these nodes and corridor influence falls to half at 1.15 km. These links guide development and local street orientation. Actual road routing still requires terrain tests. Secondary centres that fall on the coastline or airport reservation move to a nearby dry site where possible.

The origin uses the Tokyo-inspired profile and a dry airport centre at 8,250 m west and 9,250 m south. Other regions orient their airport relative to their own survey. The model allows inland sites in all profiles, including the Osaka-inspired one. It does not reproduce Kansai's artificial island.
