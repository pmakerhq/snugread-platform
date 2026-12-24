member = goal.member(Current.user)

json.extract! goal, :id, :book_id
json.percentage goal.percentage.to_f
json.page goal.page
json.title goal.title_for(Current.user)
json.started_by goal.user.name
json.mine goal.user_id == Current.user.id
json.status goal.members.find { _1.user_id == Current.user.id }&.status || "invited"
# Only those who joined see who else did, and whether they got there. No row id: a gap would tell that someone declined.
json.members member ? goal.joined_members : [] do |other|
  json.user_id other.user_id
  json.name other.user.name
  json.me other.user_id == Current.user.id
  json.reached other.reached?
end
