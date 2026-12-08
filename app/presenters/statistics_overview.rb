# Aggregate numbers for GET /statistics/overview. Every key is always present:
# counts are 0 and averages/medians are nil when there is no data.
class StatisticsOverview
  MAX_WAITING_MINUTES = 24 * 60
  MAX_KMH = 150
  WAITING_TIME_BUCKETS = [[1, 5], [6, 10], [11, 20], [21, 30], [31, 60], [61, 120], [121, 240],
    [241, MAX_WAITING_MINUTES]].freeze
  SPEED_KMH_SQL = "(trips.distance / 1000.0) / (#{Trip::DURATION_HOURS_SQL})".freeze

  def to_h
    {
      totals: totals,
      driver_genders: split(Ride, :gender, Ride::GENDER),
      vehicles: split(Ride, :vehicle, Ride::VEHICLES),
      # `experience` defaults to "good", so only count rides with real details.
      experiences: split(Ride.described, :experience, Ride::EXPERIENCES)
        .transform_keys { |e| e.parameterize.underscore },
      travelling_with: travelling_with,
      waiting_time: waiting_time,
      trip_duration: median_stats(Trip.with_plausible_duration, Trip::DURATION_HOURS_SQL, :hours),
      speed: median_stats(
        Trip.with_plausible_duration.where("trips.distance > 0")
          .where("#{SPEED_KMH_SQL} BETWEEN 1 AND #{MAX_KMH}"),
        SPEED_KMH_SQL, :kmh
      ),
      generated_at: Time.current
    }
  end

  private

  def totals
    rides, stories, photos, videos = Ride.pick(
      Arel.sql("COUNT(*)"),
      Arel.sql("COUNT(*) FILTER (WHERE NULLIF(rides.story, '') IS NOT NULL)"),
      Arel.sql("COUNT(*) FILTER (WHERE NULLIF(rides.photo, '') IS NOT NULL)"),
      Arel.sql("COUNT(*) FILTER (WHERE NULLIF(rides.youtube, '') IS NOT NULL)")
    )
    trips, metres, hitchhikers = Trip.pick(
      Arel.sql("COUNT(*)"),
      Arel.sql("COALESCE(SUM(trips.distance), 0)"),
      Arel.sql("COUNT(DISTINCT trips.user_id)")
    )
    {
      trips:, rides:, km: metres.to_i / 1000, stories:, photos:, videos:, hitchhikers:,
      countries: CountryDistance.where.not(country_code: [nil, ""]).distinct.count(:country_code)
    }
  end

  def split(scope, column, values)
    counts = scope.where(column => values).group(column).count
    values.index_with { |v| counts.fetch(v, 0) }
  end

  def travelling_with
    c = Trip.where.not(travelling_with: nil).group(:travelling_with).count
    {
      alone: c.fetch(0, 0), in_pairs: c.fetch(1, 0), with_three: c.fetch(2, 0),
      with_four: c.fetch(3, 0), with_five_or_more: c.sum { |n, count| (n >= 4) ? count : 0 }
    }
  end

  def waiting_time
    count, avg, median, *buckets = Ride.where(waiting_time: 1..MAX_WAITING_MINUTES).pick(
      Arel.sql("COUNT(*)"),
      Arel.sql("AVG(rides.waiting_time)"),
      Arel.sql("percentile_cont(0.5) WITHIN GROUP (ORDER BY rides.waiting_time)"),
      *WAITING_TIME_BUCKETS.map { |min, max|
        Arel.sql("COUNT(*) FILTER (WHERE rides.waiting_time BETWEEN #{min} AND #{max})")
      }
    )
    {
      rides: count,
      average_minutes: avg&.to_f&.round(1),
      median_minutes: median&.to_f&.round(1),
      buckets: WAITING_TIME_BUCKETS.zip(buckets).map { |(min, max), rides| {min:, max:, rides:} }
    }
  end

  def median_stats(scope, expr, unit)
    count, avg, median = scope.pick(
      Arel.sql("COUNT(*)"),
      Arel.sql("AVG(#{expr})"),
      Arel.sql("percentile_cont(0.5) WITHIN GROUP (ORDER BY #{expr})")
    )
    {trips: count, "average_#{unit}": avg&.to_f&.round(1), "median_#{unit}": median&.to_f&.round(1)}
  end
end
