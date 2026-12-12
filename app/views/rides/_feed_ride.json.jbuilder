# A ride with a compact summary of its trip, for the story feed (GET /rides).
# Uses preloaded associations only; see RidesController#index.
json.id ride.id
json.number ride.number
json.title ride.title
json.story ride.story
json.experience ride.experience
json.vehicle ride.vehicle
json.gender ride.gender
json.waiting_time ride.waiting_time
json.duration ride.duration
json.youtube ride.youtube.presence
json.tags ride.tags.map(&:name)
json.likes ride.likes_count.to_i
json.already_liked @liked_ride_ids.include?(ride.id)
json.photo_caption ride.photo_caption
if ride.photo_url.nil?
  json.photo nil
else
  json.photo do
    json.url ride.photo.url
    json.small { json.url ride.photo.small.url }
    json.thumb { json.url ride.photo.thumb.url }
  end
end
json.trip do
  trip = ride.trip
  json.id trip.id
  json.to_param trip.to_param
  json.departure trip.departure
  json.arrival trip.arrival
  json.distance trip.distance
  json.travelling_with trip.travelling_with
  json.rides_count trip.rides_count
  json.country_codes trip.country_distances.map(&:country_code).compact_blank.uniq
  json.origin do
    json.name trip.from_name
    json.city trip.from_city
    json.country_code trip.from_country_code
    json.sanitized_address trip.sanitize_address("from")
  end
  json.destination do
    json.name trip.to_name
    json.city trip.to_city
    json.country_code trip.to_country_code
    json.sanitized_address trip.sanitize_address("to")
  end
  json.user do
    json.username trip.user.username
    json.gender trip.user.gender
    json.md5_email trip.user.md5_email
    json.avatar_url trip.user.display_avatar_url
  end
end
