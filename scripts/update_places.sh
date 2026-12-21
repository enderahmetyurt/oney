#!/bin/sh
# Refreshes Resources/places.json from OpenStreetMap (Overpass API). Data © OpenStreetMap contributors, ODbL.
set -e
B="41.07,37.15,41.18,37.42"
curl -s -m 120 -A "UnyeCityApp/0.1" https://overpass-api.de/api/interpreter --data-urlencode "data=[out:json][timeout:90];(nwr[\"natural\"=\"beach\"]($B);nwr[\"leisure\"~\"^(park|playground)$\"]($B);nwr[\"amenity\"~\"^(toilets|pharmacy|parking|fuel)$\"]($B);nwr[\"tourism\"~\"^(attraction|viewpoint|museum)$\"]($B);nwr[\"historic\"~\"^(castle|monument|ruins|archaeological_site)$\"]($B););out center tags;" \
  | python3 -I -c "import json,sys; d=json.load(sys.stdin); json.dump({'elements': d['elements']}, sys.stdout, ensure_ascii=False, separators=(',',':'))" > "$(dirname "$0")/../Resources/places.json"
echo "places.json updated"
