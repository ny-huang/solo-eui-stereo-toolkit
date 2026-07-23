function nnearest_frame, date_obs, ref_time
;input-- date_obs is the string array to search in, in any string form readale using anytim. 
;     -- date_obs can be achieved by date_obs = n_name2date(filelist)
;         ref_time is the time to look (string)


n = n_elements(date_obs)
date_obs_ = date_obs
;if strmatch(ref_time, "*T*") then ref_time_ = (strsplit(ref_time, "T", /extract))[1] else ref_time_ = ref_time
;if strmatch(date_obs[0], "*T*") then for i =0, n-1 do date_obs_[i] = (strsplit(date_obs[i], "T", /extract))[1] else date_obs_ = date_obs

ref_anyt = anytim(ref_time)
date_anyt = dblarr(n)
for i = 0, n-1 do date_anyt[i] = anytim(date_obs_[i])

j = min(abs(date_anyt - ref_anyt), w)

return, w


end