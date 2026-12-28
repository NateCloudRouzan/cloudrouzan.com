import { useEffect, useRef, useState } from "react";
import L from "leaflet";
import "leaflet/dist/leaflet.css";
import "./map.css";
import type { Entry } from "./main";

type Point = [number, number];
type Props = {
  trips: Entry[];
  picking: boolean;
  point?: Point;
  onPick: (point: Point) => void;
};

function reset(map: L.Map, world: boolean) {
  map.closePopup();
  map.fitBounds(world ? [[-55,-179],[76,179]] : [[24,-125],[50,-66]], {
    padding: [8,8], animate: false,
  });
}

export default function TravelMap({ trips, picking, point, onPick }: Props) {
  const host = useRef<HTMLDivElement>(null);
  const instance = useRef<L.Map | null>(null);
  const [world, setWorld] = useState(true);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    const map = L.map(host.current!, {
      minZoom: 0, maxZoom: 19, zoomSnap: 0.1, scrollWheelZoom: false,
      maxBounds: [[-85,-180],[85,180]], maxBoundsViscosity: 1,
    });
    instance.current = map;
    L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
      noWrap: true, bounds: [[-85, -180], [85, 180]], maxZoom: 19,
      attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors',
    }).on("tileerror", () => setFailed(true)).addTo(map);
    reset(map, true);
    const observer = new ResizeObserver(() => map.invalidateSize());
    observer.observe(host.current!);
    return () => { observer.disconnect(); map.remove(); instance.current = null; };
  }, []);

  useEffect(() => {
    const map = instance.current!;
    const pins = L.layerGroup().addTo(map);
    const groups = new Map<string, Entry[]>();
    for (const trip of trips) {
      if (!trip.point) continue;
      const key = trip.point.join(",");
      groups.set(key, [...(groups.get(key) ?? []), trip]);
    }
    for (const group of groups.values()) {
      const content = document.createElement("div");
      content.className = "trip-links";
      for (const trip of group) {
        const link = document.createElement("a");
        link.href = "#trip-" + trip.id;
        link.textContent = trip.title + " · " + trip.date + " →";
        if (trip.photo) {
          const image = new Image();
          image.src = trip.photo;
          image.alt = "";
          link.prepend(image);
        }
        content.append(link);
      }
      const label = group.map(t => t.title).join(", ");
      L.marker(group[0].point!, { alt: label, title: label })
        .bindPopup(content, { maxHeight: 220, maxWidth: 210 }).addTo(pins);
    }
    if (picking && point) L.circleMarker(point, {color:"#152833",fillColor:"#ffb54e",fillOpacity:1}).addTo(pins);
    function pick({latlng}: L.LeafletMouseEvent) {
      if (Math.abs(latlng.lng) <= 180 && Math.abs(latlng.lat) <= 85)
        onPick([+latlng.lat.toFixed(4), +latlng.lng.toFixed(4)]);
    }
    if (picking) map.on("click", pick);
    return () => { map.off("click", pick); pins.remove(); };
  }, [trips, picking, point, onPick]);

  return <section aria-label="Trip map" className={picking ? "atlas picking" : "atlas"}>
    <div className="map-tools">
      {[true,false].map(view => <button key={String(view)} aria-pressed={world === view}
        onClick={() => { setWorld(view); reset(instance.current!, view); }}>
        {view ? "World" : "US"}
      </button>)}
    </div>
    <div ref={host} aria-label="Interactive travel map"/>
    {failed && <p>Some map tiles didn’t load. Reload to try again.</p>}
    <p>{picking ? "Tap the map to place or move your pin." : "Drag to explore, use + and − to zoom, or select a pin to see a trip."}</p>
  </section>;
}
