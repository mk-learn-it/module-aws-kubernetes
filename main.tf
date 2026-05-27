provider "aws" {
  region = var.aws_region
}

locals {
  cluster_name = "${var.cluster_name}-${var.env_name}"
}

# ==============================================================================
# EKS Cluster Resources
# ==============================================================================

resource "aws_iam_role" "ms_cluster" {
  name = "${local.cluster_name}-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "eks.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })
})

resource "aws_iam_role_policy_attachment" "ms_cluster_AmazonEKSClusterPolicy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  role       = aws_iam_role.ms_cluster.name
}

resource "aws_security_group" "ms_cluster" {
  name        = "${local.cluster_name}-sg"
  description = "Cluster communication with worker nodes"
  vpc_id      = var.vpc_id

  ingress {
    description = "Inbound traffic from within the security group"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = {
    Name = "${local.cluster_name}-sg"
  }
}

resource "aws_eks_cluster" "ms_up_running" {
  name     = local.cluster_name
  role_arn = aws_iam_role.ms_cluster.arn

  vpc_config {
    security_group_ids = [aws_security_group.ms_cluster.id]
    subnet_ids         = var.cluster_subnet_ids
  }

  depends_on = [
    aws_iam_role_policy_attachment.ms_cluster_AmazonEKSClusterPolicy
  ]
}

# ==============================================================================
# EKS Worker Nodes Resources
# ==============================================================================

resource "aws_iam_role" "ms_node" {
  name = "${local.cluster_name}-node-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })
})

resource "aws_iam_role_policy_attachment" "ms_node_AmazonEKSWorkerNodePolicy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
  role       = aws_iam_role.ms_node.name
}

resource "aws_iam_role_policy_attachment" "ms_node_AmazonEKS_CNI_Policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
  role       = aws_iam_role.ms_node.name
}

resource "aws_iam_role_policy_attachment" "ms_node_AmazonEC2ContainerRegistryReadOnly" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
  role       = aws_iam_role.ms_node.name
}

resource "aws_eks_node_group" "ms_node_group" {
  cluster_name    = aws_eks_cluster.ms_up_running.name
  node_group_name = "microservices"
  node_role_arn   = aws_iam_role.ms_node.arn
  subnet_ids      = var.nodegroup_subnet_ids

  scaling_config {
    desired_size = var.nodegroup_desired_size
    max_size     = var.nodegroup_max_size
    min_size     = var.nodegroup_min_size
  }

  disk_size      = var.nodegroup_disk_size
  instance_types = var.nodegroup_instance_types

  depends_on = [
    aws_iam_role_policy_attachment.ms_node_AmazonEKSWorkerNodePolicy,
    aws_iam_role_policy_attachment.ms_node_AmazonEKS_CNI_Policy,
    aws_iam_role_policy_attachment.ms_node_AmazonEC2ContainerRegistryReadOnly,
  ]
}

# Modernized Kubeconfig via standard AWS CLI native token commands
resource "local_file" "kubeconfig" {
  content  = <<KUBECONFIG
apiVersion: v1
clusters:
- cluster:
    certificate-authority-data: ${aws_eks_cluster.ms_up_running.certificate_authority[0].data}
    server: ${aws_eks_cluster.ms_up_running.endpoint}
  name: ${aws_eks_cluster.ms_up_running.arn}
contexts:
- context:
    cluster: ${aws_eks_cluster.ms_up_running.arn}
    user: ${aws_eks_cluster.ms_up_running.arn}
  name: ${aws_eks_cluster.ms_up_running.arn}
current-context: ${aws_eks_cluster.ms_up_running.arn}
kind: Config
preferences: {}
users:
- name: ${aws_eks_cluster.ms_up_running.arn}
  user:
    exec:
      apiVersion: client.authentication.k8s.io/v1
      command: aws
      args:
        - "eks"
        - "get-token"
        - "--cluster-name"
        - "${aws_eks_cluster.ms_up_running.name}"
KUBECONFIG
  filename = "${path.get}/kubeconfig"
}
