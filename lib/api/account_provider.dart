/// Which account service backs the signed-in session.
///
/// Hiemal can run with a MyAnimeList account or an AniList account. Only one
/// account is active at a time; the active provider decides where list reads
/// and writes go. Anonymous content browsing (search, details, schedules)
/// still uses the MAL-shaped data sources in both modes.
enum AccountProvider { mal, anilist }
