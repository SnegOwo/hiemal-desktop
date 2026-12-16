class UserMangaStatistics {
  final double? numItemsReading;
  final double? numItemsCompleted;
  final double? numItemsOnHold;
  final double? numItemsDropped;
  final double? numItemsPlanToRead;
  final double? numItems;
  final double? numDaysRead;
  final double? numDaysReading;
  final double? numDaysCompleted;
  final double? numDaysOnHold;
  final double? numDaysDropped;
  final double? numChapters;
  final double? numVolumes;
  final double? numTimesReread;
  final double? meanScore;

  UserMangaStatistics(
      {this.numItemsReading,
      this.numItemsCompleted,
      this.numItemsOnHold,
      this.numItemsDropped,
      this.numItemsPlanToRead,
      this.numItems,
      this.numDaysRead,
      this.numDaysReading,
      this.numDaysCompleted,
      this.numDaysOnHold,
      this.numDaysDropped,
      this.numChapters,
      this.numVolumes,
      this.numTimesReread,
      this.meanScore});

  factory UserMangaStatistics.fromJson(Map<String, dynamic>? json) {
    double? num(String key) => double.tryParse('${json?[key]}');
    return json != null
        ? UserMangaStatistics(
            meanScore: num("mean_score"),
            // MAL total-days key varies (num_days / num_days_read); accept both.
            numDaysRead: num("num_days") ?? num("num_days_read"),
            numDaysReading: num("num_days_reading"),
            numDaysCompleted: num("num_days_completed"),
            numDaysOnHold: num("num_days_on_hold"),
            numDaysDropped: num("num_days_dropped"),
            numChapters: num("num_chapters"),
            numVolumes: num("num_volumes"),
            numItems: num("num_items"),
            numItemsCompleted: num("num_items_completed"),
            numItemsDropped: num("num_items_dropped"),
            numItemsOnHold: num("num_items_on_hold"),
            numItemsPlanToRead: num("num_items_plan_to_read"),
            numItemsReading: num("num_items_reading"),
            numTimesReread: num("num_times_reread"))
        : UserMangaStatistics();
  }

  Map<String, dynamic> toJson() {
    return {
      "num_items_reading": numItemsReading,
      "num_items_completed": numItemsCompleted,
      "num_items_on_hold": numItemsOnHold,
      "num_items_dropped": numItemsDropped,
      "num_items_plan_to_read": numItemsPlanToRead,
      "num_items": numItems,
      "num_days_read": numDaysRead,
      "num_days_reading": numDaysReading,
      "num_days_completed": numDaysCompleted,
      "num_days_on_hold": numDaysOnHold,
      "num_days_dropped": numDaysDropped,
      "num_chapters": numChapters,
      "num_volumes": numVolumes,
      "num_times_reread": numTimesReread,
      "mean_score": meanScore
    };
  }
}
