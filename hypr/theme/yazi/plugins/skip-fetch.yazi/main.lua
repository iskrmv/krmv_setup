-- skip-fetch.yazi: a "fetcher" that does nothing.
-- yazi runs a MIME fetcher on every file it lists, and that reads the start of each file. On a phone mounted with MTP
-- (~/Phone) every read is a request to the phone, and a folder with many big files (zips, videos) never finishes loading.
-- yazi.toml sends everything under a folder named Phone to this plugin instead, so the folder is only LISTED, nothing is read.
-- Files are still opened and copied normally when you ask for it.
local M = {}

function M:fetch()
	return true
end

return M
