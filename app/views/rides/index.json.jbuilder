json.total_count @rides.total_count
json.total_pages @rides.total_pages
json.current_page @rides.current_page
json.per_page @per
json.rides @rides, partial: "rides/feed_ride", as: :ride
