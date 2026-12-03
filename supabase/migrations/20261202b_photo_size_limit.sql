-- Listing photos are resized in the browser/app (1280px, JPEG) before upload,
-- so anything over 2 MB is a full-size original that slipped through.
update storage.buckets set file_size_limit = 2097152 where id = 'listing-photos';
