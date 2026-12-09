import '../../../core/geo/geo_point.dart';
import '../domain/entities/place.dart';

abstract final class PlacesCatalog {
  static const currentLocation = Place(
    id: 'current',
    name: 'Current location',
    address: 'Sheikh Mohammed bin Rashid Blvd, Downtown Dubai',
    location: GeoPoint(25.1950, 55.2760),
  );

  static const all = <Place>[
    Place(id: 'p_burj_khalifa', name: 'Burj Khalifa', address: '1 Sheikh Mohammed bin Rashid Blvd, Downtown Dubai', location: GeoPoint(25.1972, 55.2744)),
    Place(id: 'p_dubai_mall', name: 'The Dubai Mall', address: 'Financial Center Rd, Downtown Dubai', location: GeoPoint(25.1985, 55.2796)),
    Place(id: 'p_marina', name: 'Dubai Marina Walk', address: 'Marina Walk, Dubai Marina', location: GeoPoint(25.0805, 55.1403)),
    Place(id: 'p_moe', name: 'Mall of the Emirates', address: 'Sheikh Zayed Rd, Al Barsha 1', location: GeoPoint(25.1181, 55.2006)),
    Place(id: 'p_dxb', name: 'Dubai International Airport (DXB) T3', address: 'Airport Rd, Al Garhoud', location: GeoPoint(25.2528, 55.3644)),
    Place(id: 'p_jbr', name: 'JBR – The Walk', address: 'Jumeirah Beach Residence', location: GeoPoint(25.0784, 55.1336)),
    Place(id: 'p_burj_al_arab', name: 'Burj Al Arab', address: 'Jumeirah St, Umm Suqeim 3', location: GeoPoint(25.1412, 55.1853)),
    Place(id: 'p_frame', name: 'Dubai Frame', address: 'Zabeel Park, Gate 3', location: GeoPoint(25.2354, 55.3003)),
    Place(id: 'p_business_bay', name: 'Business Bay Metro Station', address: 'Sheikh Zayed Rd, Business Bay', location: GeoPoint(25.1913, 55.2603)),
    Place(id: 'p_deira_cc', name: 'City Centre Deira', address: '8th St, Port Saeed, Deira', location: GeoPoint(25.2523, 55.3329)),
    Place(id: 'p_internet_city', name: 'Dubai Internet City', address: 'Al Sufouh 2', location: GeoPoint(25.0957, 55.1588)),
    Place(id: 'p_al_fahidi', name: 'Al Fahidi Historical District', address: 'Al Fahidi St, Bur Dubai', location: GeoPoint(25.2635, 55.2972)),
    Place(id: 'p_d3', name: 'Dubai Design District (d3)', address: 'Al Khail Rd, d3', location: GeoPoint(25.1865, 55.2985)),
    Place(id: 'p_global_village', name: 'Global Village', address: 'Sheikh Mohammed bin Zayed Rd', location: GeoPoint(25.0697, 55.3053)),
    Place(id: 'p_atlantis', name: 'Atlantis, The Palm', address: 'Crescent Rd, Palm Jumeirah', location: GeoPoint(25.1304, 55.1171)),
    Place(id: 'p_difc', name: 'DIFC Gate Village', address: 'Gate Village, DIFC', location: GeoPoint(25.2116, 55.2809)),
    Place(id: 'p_city_walk', name: 'City Walk', address: 'Al Safa St, Al Wasl', location: GeoPoint(25.2077, 55.2627)),
  ];
}
