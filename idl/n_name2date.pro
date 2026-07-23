function n_name2date, name, timeonly=timeonly
;name can be a filelist

time01=[]
date_obs1=[]
for i = 0, n_elements(name)-1 do begin
  
name_ =file_basename(name[i])
date_ = strsplit(name_, "_", /extract)

if strmatch(name_, "*iris*") then begin
  date0 = strjoin([strmid(date_[2], 0, 4), strmid(date_[2], 4, 2), strmid(date_[2], 6, 2)], "-")
  time0 = strjoin([strmid(date_[3], 0, 2), strmid(date_[3], 2, 2), strmid(date_[3], 4, 2)], ":")
  date_obs = date0+'T'+time0
endif else if strmatch(name_, "*bbso*") then begin
  date0 = strjoin([strmid(date_[3], 0, 4), strmid(date_[3], 4, 2), strmid(date_[3], 6, 2)], "-")
  time0 = strjoin([strmid(date_[4], 0, 2), strmid(date_[4], 2, 2), strmid(date_[4], 4, 2)], ":")
  date_obs = date0+'T'+time0
endif else if strmatch(name_, "*FISS*") then begin
  date0 = strjoin([strmid(date_[1], 0, 4), strmid(date_[1], 4, 2), strmid(date_[1], 6, 2)], "-")
  time0 = strjoin([strmid(date_[2], 0, 2), strmid(date_[2], 2, 2), strmid(date_[2], 4, 2)], ":")
  date_obs = date0+'T'+time0
endif else if strmatch(name_, "cal*") then begin
  date0 = '20'+strjoin([strmid(date_[1], 0, 2), strmid(date_[1], 2, 2), strmid(date_[1], 4, 2)], "-")
  time0 = strjoin([strmid(date_[2], 0, 2), strmid(date_[2], 2, 2), strmid(date_[2], 4, 2)], ":")
  date_obs = date0+'T'+time0
endif else if strmatch(name_, "*aia*") then begin
  date__ =(strsplit(date_[2], ".", /extract))[1]
  time0 = strjoin([strmid(date__, 11, 2), strmid(date__, 13, 2), strmid(date__, 15, 2)], ":")
  date_obs = strmid(date__, 0, 10)+'T'+time0
endif else if strmatch(name_, "*hmi.Ic*") then begin
  date0 = strjoin([strmid(date_[1], 4, 4), strmid(date_[1], 8, 2), strmid(date_[1], 10, 2)], "-")
  time0 = strjoin([strmid(date_[2], 0, 2), strmid(date_[2], 2, 2), strmid(date_[2], 4, 2)], ":")
  
  date_obs = date0+'T'+time0
endif else if strmatch(name_, "*eui*") then begin
  date0 = strjoin([strmid(date_[3], 0, 4), strmid(date_[3], 4, 2), strmid(date_[3], 6, 2)], "-")
  time0 = strjoin([strmid(date_[3], 9, 2), strmid(date_[3], 11, 2), strmid(date_[3], 13, 2)], ":")+'.'+strmid(date_[3], 15, 2)
  date_obs = date0+'T'+time0
endif else if strmatch(name_, "*Bh*") then begin
  date0 = strjoin([strmid(date_[0], 0, 4), strmid(date_[0], 4, 2), strmid(date_[0], 6, 2)], "-")
  time0 = strjoin([strmid(date_[0], 8, 2), strmid(date_[0], 10, 2), strmid(date_[0], 12, 2)], ":")
  date_obs = date0+'T'+time0
endif else if strmatch(name_, "*VBI*") or strmatch(name_, "*VISP*") then begin
  date0 = strjoin([date_[1], date_[2], strmid(date_[3], 0, 2)], "-")
  time0 = strjoin([strmid(date_[3], 3, 2), date_[4], date_[5]], ":")+'.'+date_[6]
  date_obs = date0+'T'+time0
endif else begin
  date0 = strjoin([strmid(date_[0], 0, 4), strmid(date_[0], 4, 2), strmid(date_[0], 6, 2)], "-")
  time0 = strjoin([strmid(date_[1], 0, 2), strmid(date_[1], 2, 2), strmid(date_[1], 4, 2)], ":")
  date_obs = date0+'T'+time0
  endelse

time01 = [time01, time0]
date_obs1 = [date_obs1, date_obs]
endfor

if keyword_set(timeonly) then return, time01 else return, date_obs1



end

