# Adopted workload landing zone: freshservice

environments = ["dev", "test"]

folder_ids = {
  dev  = "folders/586967896504" # Belgium / fo-becfr-dev / fo-becfr-v2-dev / fo-becfr-v2-dev-it
  test = "folders/720088459677" # Belgium / fo-becfr-test / fo-becfr-v2-test / fo-becfr-v2-test-it
}

budget_amount = 100

adopted = {
  owner               = "it"
  notes               = "Adopted from existing GCP estate (baseline compliance score: 58.3/100)."
  gitlab_repo_enabled = false
  projects = {
    dev = {
      project_id = "pj-becfr-freshservice-dev"
      extra_labels = {
        bu   = "it"
        type = "apps"
      }
    }
    test = {
      project_id = "pj-becfr-freshservice-test"
      extra_labels = {
        bu   = "it"
        type = "apps"
      }
    }
  }
}
