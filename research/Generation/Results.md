# Calibration results

Five training seeds and three evaluation seeds per target. Lower scores indicate a closer fit on the selected street metrics. The change is a relative drop in error. The comparison does not measure visual realism.

Primary references use the published network where available. New York uses all five boroughs. The additional Manhattan run and ten extra U.S. center samples are excluded from the primary rollup.

City | Reference | Generator | Start | Tuned | Drop | Four-way tuned / target | Fallbacks
---|---|---|---:|---:|---:|---:|---:
Seattle | Boeing 2019 | Dunehaven | 0.561 | 0.182 | 67.6% | 37.1% / 36.9% | 0
San Francisco | Boeing 2019 | Cape Meridian | 1.399 | 0.355 | 74.6% | 43.5% / 45.4% | 0
Chicago | Boeing 2019 | Lake Orra | 0.962 | 0.169 | 82.4% | 55.7% / 50.7% | 0
Los Angeles | Boeing 2019 | Dunehaven | 0.688 | 0.128 | 81.5% | 27.8% / 27.3% | 0
Denver | Boeing 2019 | Northglass | 0.671 | 0.096 | 85.7% | 42.0% / 41.6% | 0
Boston | Boeing 2019 | Reedbank | 1.165 | 0.277 | 76.3% | 19.2% / 21.1% | 0
New York | NYC | Dunehaven | 0.489 | 0.252 | 48.4% | 45.1% / 44.1% | 0
Manhattan | Manhattan only | Cape Meridian | 1.292 | 0.184 | 85.7% | 58.0% / 57.2% | 0
Phoenix | Boeing 2019 | Azhar | 1.662 | 0.098 | 94.1% | 17.6% / 17.1% | 0
Dallas | Boeing 2019 | Belrive | 0.968 | 0.330 | 65.9% | 45.4% / 31.7% | 0
Houston | Boeing 2019 | Reedbank | 0.584 | 0.152 | 73.9% | 27.1% / 30.7% | 0
Melbourne | Boeing 2019 | Dunehaven | 1.128 | 0.156 | 86.2% | 37.7% / 33.2% | 0
Sydney | Boeing 2019 | Linden Sound | 2.369 | 0.473 | 80.0% | 13.0% / 8.7% | 0
London | Boeing 2019 | Belrive | 1.976 | 0.920 | 53.5% | 44.0% / 7.0% | 0
Amsterdam | Boeing 2019 | Reedbank | 1.442 | 0.401 | 72.2% | 19.0% / 20.5% | 0
Stockholm | Boeing 2019 | Linden Sound | 2.526 | 0.622 | 75.4% | 14.3% / 14.1% | 0
Paris | Boeing 2019 | Belrive | 1.536 | 0.633 | 58.8% | 47.9% / 24.0% | 0
Hong Kong | Boeing 2019 | Cape Meridian | 2.822 | 0.975 | 65.5% | 14.6% / 17.4% | 0
Tokyo | Boeing 2019 | Northglass | 1.282 | 0.242 | 81.1% | 21.2% / 18.6% | 0
Singapore | Boeing 2019 | Cape Meridian | 2.426 | 0.606 | 75.0% | 19.9% / 21.5% | 0
Osaka | Boeing 2019 | Reedbank | 1.038 | 0.225 | 78.3% | 28.1% / 29.2% | 0
Barcelona | Boeing 2019 | Azhar | 1.928 | 0.445 | 76.9% | 27.5% / 30.3% | 0
Madrid | Boeing 2019 | Belrive | 1.748 | 0.724 | 58.6% | 47.0% / 21.0% | 0
Lisbon | Boeing 2019 | Dunehaven | 1.576 | 0.309 | 80.4% | 13.9% / 15.4% | 0
Fukuoka | OSM sample | Reedbank | 0.888 | 0.155 | 82.6% | 30.1% / 33.4% | 0
Sapporo | OSM sample | Northglass | 1.098 | 0.237 | 78.5% | 43.8% / 41.2% | 0
Porto | OSM sample | Dunehaven | 1.334 | 0.184 | 86.2% | 14.2% / 16.1% | 0
Kuala Lumpur | OSM sample | Lake Orra | 1.794 | 0.345 | 80.8% | 12.9% / 12.1% | 0
Auckland | OSM sample | Linden Sound | 2.259 | 0.488 | 78.4% | 18.0% / 17.2% | 0
Seattle | OSM sample | Dunehaven | 0.590 | 0.291 | 50.7% | 40.6% / 40.0% | 0
San Francisco | OSM sample | Cape Meridian | 1.217 | 0.186 | 84.7% | 55.6% / 55.2% | 0
Chicago | OSM sample | Lake Orra | 0.914 | 0.122 | 86.6% | 48.4% / 49.1% | 0
Los Angeles | OSM sample | Dunehaven | 0.769 | 0.278 | 63.9% | 30.3% / 33.0% | 0
Denver | OSM sample | Northglass | 0.709 | 0.112 | 84.2% | 57.3% / 58.7% | 0
Boston | OSM sample | Reedbank | 1.173 | 0.305 | 74.0% | 29.5% / 26.7% | 0
Lower Manhattan center | OSM sample | Dunehaven | 0.918 | 0.203 | 77.9% | 49.9% / 46.8% | 0
Phoenix | OSM sample | Azhar | 0.599 | 0.190 | 68.2% | 41.4% / 40.5% | 0
Dallas | OSM sample | Belrive | 1.159 | 0.608 | 47.5% | 47.4% / 32.0% | 1
Houston | OSM sample | Reedbank | 0.349 | 0.156 | 55.3% | 56.6% / 54.8% | 0

[Method and caveats](README.md) · [Fieldbook](Estuary-Fieldbook.html) · [Boeing’s published targets](https://arxiv.org/pdf/1808.00600#page=7) · [U.S. municipal data](https://github.com/gboeing/street-network-analysis/tree/1373d4e612fa4f9cc65be7e2eb057e4c733acf78/cities-usa) · [© OpenStreetMap contributors](https://www.openstreetmap.org/copyright) via [Overpass](https://overpass-api.de/).
