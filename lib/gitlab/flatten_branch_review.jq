# Reshape the open merge request on a source branch, with its head pipeline
# and that pipeline's jobs, into the shape the escape check reads: which jobs
# left an artifacts archive, and whether each has finished.
#
# Input:  {iid, targetBranch, headPipeline: {id, status,
#           jobs: {nodes: [{id, name, status, artifacts: {nodes: [{fileType}]}}]}}}
# Output: {iid, base, pipeline: {id, status} | null,
#          jobs: [{id, name, status, archive}]}
#
# GraphQL ids are gid://gitlab/Ci::Build/123; the REST endpoints the archive
# is downloaded from take the trailing number.

# The number at the end of a GraphQL global id.
def numeric_id:
  (. // "")
  | split("/")
  | last;

# Whether a job's artifacts include the archive of what it kept.
def has_archive:
  [ (.artifacts.nodes // [])[] | .fileType ]
  | index("ARCHIVE") != null;

# The pipeline, or null when the merge request has none yet.
def pipeline:
  if .headPipeline == null then null
  else { id: (.headPipeline.id | numeric_id), status: .headPipeline.status }
  end;

# One job as the check reads it.
def job:
  { id: (.id | numeric_id), name: .name, status: .status, archive: has_archive };

{
  iid: .iid,
  base: .targetBranch,
  pipeline: pipeline,
  jobs: [ (.headPipeline.jobs.nodes // [])[] | job ]
}
