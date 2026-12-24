class UpdateConfig {
  const UpdateConfig._();

  static const githubOwner = 'IbrIx-ibra7im';
  static const repository = 'Demo-Template';
  static const userAgent = 'DaleelAlMawaqi-Updater';
  static const manifestAssetName = 'update.json';
  static const requestTimeout = Duration(seconds: 15);
  static const cacheDuration = Duration(minutes: 30);

  static const releasesUrl =
      'https://github.com/$githubOwner/$repository/releases';
  static const latestReleaseApiUrl =
      'https://api.github.com/repos/$githubOwner/$repository/releases/latest';
  static const releasesApiUrl =
      'https://api.github.com/repos/$githubOwner/$repository/releases?per_page=100';
}
