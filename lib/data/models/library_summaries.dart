class ArtistSummary {
  const ArtistSummary({required this.name, required this.trackCount});

  final String name;
  final int trackCount;
}

class AlbumSummary {
  const AlbumSummary({required this.album, required this.artist, required this.trackCount});

  final String album;
  final String artist;
  final int trackCount;
}
