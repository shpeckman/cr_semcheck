# HashInitialCapacity — the hash grows 8 → 16 → 32 … rehashing every
# entry each time, though `users.size` says how many are coming.
def by_name(users : Array(String)) : Hash(String, Int32)
  index = {} of String => Int32
  users.each do |user|
    index[user] = user.size
  end
  index
end

# A known iteration count: `n.times` fills exactly n entries.
def squares(n : Int32) : Hash(Int32, Int32)
  table = Hash(Int32, Int32).new
  n.times { |i| table[i] = i * i }
  table
end
