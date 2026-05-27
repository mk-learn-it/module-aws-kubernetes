output "eks_cluster_id" {
  value = aws_eks_cluster.ms_up_running.id
}

output "eks_cluster_name" {
  value = aws_eks_cluster.ms_up_running.name
}

output "eks_cluster_certificate_data" {
  value = aws_eks_cluster.ms_up_running.certificate_authority[0].data
}

output "eks_cluster_endpoint" {
  value = aws_eks_cluster.ms_up_running.endpoint
}

output "eks_cluster_nodegroup_id" {
  value = aws_eks_node_group.ms_node_group.id
}
