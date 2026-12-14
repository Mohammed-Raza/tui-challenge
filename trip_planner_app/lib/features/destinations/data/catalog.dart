import '../../../core/api.dart';
import '../../../core/load.dart';
import '../domain/cities.dart';

class Catalog extends ApiSource<CityCatalog> implements CityRepository {
  Catalog(Api api) : super(api, Operation.catalog, 'cities');
  @override
  CityCatalog parse(List<dynamic> rows) {
    final cities = <City>[];
    var partial = false;
    for (final row in rows) {
      final name = row is Map ? row['name'] : null;
      if (name is! String || name.trim().isEmpty) {
        partial = true;
        continue;
      }
      final path = row['imageUrl'];
      final relative = path is String && path.trim().isNotEmpty
          ? Uri.tryParse(path.trim())
          : null;
      final url = relative == null ? null : api.base!.resolveUri(relative);
      final image = validUrl(url) ? url : null;
      if (image == null) partial = true;
      cities.add(City(name.trim(), image));
    }
    return CityCatalog(cities, partial: partial);
  }
}
