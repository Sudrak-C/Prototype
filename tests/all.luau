--!nocheck
-- Every test, side by side: `lune run tests/all` from the repo's folder. Ends with an
-- error code if anything is wrong. (LUNE = the program to run, if it isn't "lune".)
local process = require("@lune/process")
local task = require("@lune/task")

local lune = process.env.LUNE or "lune"
local jobs = { { "tests/poses" }, { "tests/pellets" }, { "tests/numbers" } }
for gun in require("./guns") do
	table.insert(jobs, { "tests/shots", gun })
	table.insert(jobs, { "tests/reload", gun })
	table.insert(jobs, { "tests/zoom", gun })
	table.insert(jobs, { "tests/leap", gun })
end

local AT_ONCE = 9
local nextJob, running, failed = 1, 0, 0
while nextJob <= #jobs or running > 0 do
	if nextJob <= #jobs and running < AT_ONCE then
		local job = jobs[nextJob]
		nextJob += 1
		running += 1
		task.spawn(function()
			local done = process.exec(lune, { "run", table.unpack(job) })
			print(table.concat(job, " ") .. "\n" .. (string.gsub(done.stdout .. done.stderr, "%s+$", "")))
			failed += if done.ok then 0 else 1
			running -= 1
		end)
	else
		task.wait(0.05)
	end
end
print(if failed == 0 then "ALL RIGHT" else failed .. " of " .. #jobs .. " went wrong")
process.exit(if failed == 0 then 0 else 1)
