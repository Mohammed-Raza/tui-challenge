import '../../../core/load.dart';

class City {
  const City(this.name, [this.image]);
  final String name;
  final Uri? image;
}

class CityCatalog {
  CityCatalog(Iterable<City> items, {this.partial = false})
    : cities = List.unmodifiable(items);
  final List<City> cities;
  final bool partial;
}

abstract interface class CityRepository implements Source<CityCatalog> {}
