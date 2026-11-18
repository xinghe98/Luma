-- 保存已完成扫描看见的视频，资料任务入队后即可释放对应记录。
CREATE TABLE scan_metadata_media (
    scan_job_id TEXT NOT NULL REFERENCES scan_jobs(id) ON DELETE CASCADE,
    media_id TEXT NOT NULL REFERENCES media_items(id) ON DELETE CASCADE,
    PRIMARY KEY (scan_job_id, media_id)
) WITHOUT ROWID;

INSERT INTO scan_metadata_media(scan_job_id, media_id)
SELECT s.id, m.id FROM scan_jobs s
JOIN media_items m ON m.source_id=s.source_id AND m.last_seen_scan_id=s.id
WHERE s.status='completed' AND m.media_type='video' AND m.status<>'missing'
AND NOT EXISTS (SELECT 1 FROM catalog_scrape_runs r WHERE r.scan_job_id=s.id);
